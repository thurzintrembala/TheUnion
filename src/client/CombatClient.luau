--!strict
-- Combate do jogador local: arma ativa, troca (1/2/3, Y no gamepad), disparo, recarga (R),
-- dispersão (mira, atirar às cegas da cobertura, movimento, "bloom" por disparo), coice
-- e efeitos. O cliente prevê tudo para resposta imediata; o servidor (Combat.luau) valida
-- e aplica o dano.
--
-- Mirar (botão direito) dá leve zoom (FOV por arma), reduz a dispersão e a velocidade
-- (Locomotion). Rolar dispensa a mira (Locomotion.aimBlocked).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local Input = require(script.Parent:WaitForChild("Input"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Locomotion = require(script.Parent:WaitForChild("Locomotion"))
local WeaponEffects = require(script.Parent:WaitForChild("WeaponEffects"))
local WeaponPose = require(script.Parent:WaitForChild("WeaponPose"))

type Weapon = WeaponConfig.Weapon

export type ShotHit = {
	position: Vector3,
	normal: Vector3?,
	part: BasePart?,
	onTarget: boolean, -- acertou um alvo que recebe dano
}

export type HitReport = {
	position: Vector3,
	amount: number,
	crit: boolean,
	headshot: boolean,
	shieldDamage: number,
	healthDamage: number,
	shieldBroken: boolean,
	killed: boolean,
	target: Model?,
}

type Ammo = { mag: number, reserve: number }

local CombatClient = {}

local WEAPON_SLOTS = { "Primary1", "Primary2", "Secondary" }

local player = Players.LocalPlayer
local remotes: { [string]: RemoteEvent } = {}

local activeSlot: string? = nil
local ammo: { [string]: Ammo } = {}
local lastShot = -math.huge
local readyAt = 0
local reloadUntil: number? = nil
local reloadStarted = 0
local nextShellAt: number? = nil -- recarga cartucho a cartucho: quando entra o próximo
local bloom = 0
local pendingShot: number? = nil -- semiautomática: clique guardado por um instante

local shotListeners: { (Weapon, { ShotHit }) -> () } = {}
local confirmListeners: { ({ HitReport }) -> () } = {}

---------------------------------------------------------------------------
-- Consultas
---------------------------------------------------------------------------

-- Números finais da arma num slot (modelo + rolagem) e os stats que ela dá na mão.
local function weaponIn(slot: string?): (Weapon?, { [string]: number })
	if not slot then
		return nil, {}
	end
	local item, roll = InventoryState.getEquippedWeapon(slot)
	if not item then
		return nil, {}
	end
	return WeaponRolls.resolve(item, roll)
end

-- Buffs temporários dos efeitos (publicados pelo servidor).
local buffs: { [string]: number } = {}
local function readBuffs()
	local raw = player:GetAttribute(CombatConfig.BuffsAttribute)
	local decoded: any = nil
	if typeof(raw) == "string" then
		local ok, result = pcall(HttpService.JSONDecode, HttpService, raw)
		decoded = if ok then result else nil
	end
	buffs = if typeof(decoded) == "table" then decoded else {}
end
player:GetAttributeChangedSignal(CombatConfig.BuffsAttribute):Connect(readBuffs)
readBuffs()

-- Stat do jogador somado ao da arma na mão e aos buffs (limites de StatsConfig.Max).
local function stat(key: string): number
	local _, weaponStats = weaponIn(activeSlot)
	local value = StatsConfig.read(player, key) + (weaponStats[key] or 0) + (buffs[key] or 0)
	local limit = StatsConfig.Max[key]
	if limit then
		value = math.min(value, limit)
	end
	local floor = WeaponRolls.Min[key]
	return if floor then math.max(value, floor) else value
end
CombatClient.stat = stat

function CombatClient.getActiveSlot(): string?
	return activeSlot
end

function CombatClient.getWeapon(): Weapon?
	return (weaponIn(activeSlot))
end

function CombatClient.getWeaponIn(slot: string): Weapon?
	return (weaponIn(slot))
end

-- Munição de um slot: pente, reserva (math.huge = infinita).
function CombatClient.getAmmo(slot: string): (number, number)
	local entry = ammo[slot]
	if not entry then
		return 0, 0
	end
	return entry.mag, entry.reserve
end

-- Progresso da recarga (0 a 1) ou nil se não está recarregando.
function CombatClient.getReloadProgress(): number?
	local untilTime = reloadUntil
	if not untilTime then
		return nil
	end
	local total = untilTime - reloadStarted
	return math.clamp((os.clock() - reloadStarted) / math.max(total, 0.01), 0, 1)
end

-- Dispersão atual em graus (meia-abertura do cone).
function CombatClient.getSpread(): number
	local weapon = CombatClient.getWeapon()
	if not weapon then
		return 0
	end
	local aiming = Locomotion.isAiming()
	local spread = if aiming then weapon.spreadAim else weapon.spreadHip
	if Locomotion.getState() == "Cover" and not aiming then
		spread *= weapon.blindFireMultiplier
	end
	if Locomotion.isMoving() then
		spread *= weapon.moveMultiplier
	end
	spread *= 1 - stat("Accuracy")
	return spread + bloom * (if aiming then 0.6 else 1)
end

-- Fatores dos stats do jogador
local function reloadFactor(): number
	return 1 / (1 + stat("ReloadSpeed"))
end
local function shotInterval(weapon: Weapon): number
	return 60 / (weapon.rpm * (1 + stat("RateOfFire")))
end

-- Quando o jogador atira (local, antes da confirmação do servidor).
function CombatClient.onShot(callback: (Weapon, { ShotHit }) -> ())
	table.insert(shotListeners, callback)
end

-- Quando o servidor confirma o dano causado.
function CombatClient.onHitConfirm(callback: ({ HitReport }) -> ())
	table.insert(confirmListeners, callback)
end

---------------------------------------------------------------------------
-- Ações
---------------------------------------------------------------------------

local function cancelReload()
	reloadUntil = nil
	nextShellAt = nil
end

local function applyAimZoom()
	local weapon = CombatClient.getWeapon()
	CameraController.setAimFieldOfView(if weapon then weapon.aimFieldOfView else nil)
end

function CombatClient.switchTo(slot: string)
	if slot == activeSlot then
		return
	end
	local weapon = weaponIn(slot)
	if not weapon or not ammo[slot] then
		return
	end
	activeSlot = slot
	cancelReload()
	bloom = 0
	readyAt = os.clock() + weapon.swapTime
	pendingShot = nil
	applyAimZoom()
	remotes.Switch:FireServer(slot)
end

local function nextWeapon()
	local start = table.find(WEAPON_SLOTS, activeSlot or "") or 0
	for offset = 1, #WEAPON_SLOTS do
		local slot = WEAPON_SLOTS[(start + offset - 1) % #WEAPON_SLOTS + 1]
		if slot ~= activeSlot and weaponIn(slot) and ammo[slot] then
			CombatClient.switchTo(slot)
			return
		end
	end
end

function CombatClient.reload()
	local slot = activeSlot
	local weapon = weaponIn(slot)
	if not slot or not weapon or reloadUntil then
		return
	end
	local entry = ammo[slot]
	if not entry or entry.mag >= weapon.magSize or entry.reserve <= 0 then
		return
	end
	local now = os.clock()
	if now < readyAt then
		return
	end
	reloadStarted = now
	if weapon.shellReload then
		-- Cartucho a cartucho: o servidor recebe um pedido por cartucho colocado
		local factor = reloadFactor()
		local shellTime = (weapon.shellTime or 0.5) * factor
		local start = (weapon.reloadStart or 0) * factor
		local needed = math.min(weapon.magSize - entry.mag, entry.reserve)
		nextShellAt = now + start + shellTime
		reloadUntil = now + start + shellTime * needed
		return
	end
	reloadUntil = now + weapon.reloadTime * reloadFactor()
	remotes.Reload:FireServer(slot)
end

-- Coloca um cartucho (recarga cartucho a cartucho). Termina com o pente cheio ou sem reserva.
local function loadShell(weapon: Weapon)
	local slot = activeSlot
	local entry = if slot then ammo[slot] else nil
	if not slot or not entry or entry.mag >= weapon.magSize or entry.reserve <= 0 then
		cancelReload()
		return
	end
	entry.mag += 1
	entry.reserve -= 1
	remotes.Reload:FireServer(slot)
	if entry.mag >= weapon.magSize or entry.reserve <= 0 then
		cancelReload()
	else
		nextShellAt = (nextShellAt or os.clock()) + (weapon.shellTime or 0.5) * reloadFactor()
	end
end

local function finishReload()
	local slot = activeSlot
	local weapon = weaponIn(slot)
	reloadUntil = nil
	if not slot or not weapon then
		return
	end
	local entry = ammo[slot]
	if not entry then
		return
	end
	local taken = math.min(weapon.magSize - entry.mag, entry.reserve)
	entry.mag += taken
	entry.reserve -= taken
end

local function rayParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = false
	return params
end

local function isDamageable(part: Instance?): boolean
	local current = part
	while current and current ~= workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
			return current:GetAttribute(StatsConfig.MaxShieldAttribute) ~= nil
				and Players:GetPlayerFromCharacter(current) == nil
		end
		current = current.Parent
	end
	return false
end

-- Direção aleatória dentro de um cone (distribuição uniforme no disco).
local function spreadDirection(forward: Vector3, halfAngle: number): Vector3
	if halfAngle <= 0 then
		return forward
	end
	local radius = halfAngle * math.sqrt(math.random())
	local theta = math.random() * 2 * math.pi
	local frame = CFrame.lookAt(Vector3.zero, forward)
	return (frame * CFrame.Angles(0, 0, theta) * CFrame.Angles(radius, 0, 0)).LookVector
end

-- Deslocamentos da origem do disparo (X = para o lado do ombro, Y = para cima), testados
-- em ordem quando a origem do corpo bate na própria cobertura.
local ORIGIN_OFFSETS = {
	Vector2.new(1.1, 0),
	Vector2.new(0, 0.9),
	Vector2.new(2.0, 0),
	Vector2.new(1.1, 0.7),
	Vector2.new(2.6, 0.3),
}
-- Acertos a menos disso (no chão) do personagem contam como "a própria cobertura".
local SELF_COVER_RADIUS = 4

local function muzzlePosition(character: Model, fallback: Vector3): Vector3
	local weapons = character:FindFirstChild("TU_Weapons")
	local model = if weapons and activeSlot then weapons:FindFirstChild(activeSlot) else nil
	local handle = if model then model:FindFirstChild("Handle") else nil
	local muzzle = if handle then handle:FindFirstChild("Muzzle") else nil
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return fallback
end

local function fire(weapon: Weapon, character: Model, root: BasePart)
	local camera = workspace.CurrentCamera
	local slot = activeSlot
	if not camera or not slot then
		return
	end
	local entry = ammo[slot]
	entry.mag -= 1
	lastShot = os.clock()

	local base = root.Position + Vector3.new(0, CombatConfig.MuzzleHeight, 0)
	local params = rayParams(character)
	local spread = math.rad(CombatClient.getSpread())
	local cameraCFrame = camera.CFrame
	local hits: { ShotHit } = {}

	-- Origens possíveis do disparo: a do corpo e, para atirar pela quina ou por cima da
	-- cobertura, pontos deslocados para o lado do ombro da câmera e para cima (é onde a
	-- arma está quando o personagem espia). Uma origem só vale se não houver parede entre
	-- ela e o corpo (não atira através da cobertura).
	local camSide = cameraCFrame.RightVector
	camSide = Vector3.new(camSide.X, 0, camSide.Z)
	camSide = if camSide.Magnitude > 0.01 then camSide.Unit else Vector3.xAxis
	local shoulder = if (cameraCFrame.Position - root.Position):Dot(camSide) >= 0 then 1 else -1
	local side = camSide * shoulder
	-- Só na cobertura: fora dela, uma parede à frente bloqueia o tiro normalmente.
	local inCover = Locomotion.getState() == "Cover"
	local candidates = { base }
	for _, offset in (if inCover then ORIGIN_OFFSETS else {}) do
		local candidate = base + side * offset.X + Vector3.new(0, offset.Y, 0)
		if not workspace:Raycast(base, candidate - base, params) then
			table.insert(candidates, candidate)
		end
	end

	-- Acerto que bloqueia o disparo colado ao personagem (a própria cobertura)?
	local function blockedNearSelf(result: RaycastResult?): boolean
		if not result or not inCover then
			return false
		end
		local flat = result.Position - root.Position
		return Vector3.new(flat.X, 0, flat.Z).Magnitude < SELF_COVER_RADIUS
	end

	local origin = base
	for index = 1, weapon.pellets do
		local direction = spreadDirection(cameraCFrame.LookVector, spread)
		-- 1) Raio da câmera: descobre o ponto mirado. Começa na altura do personagem para
		--    não acertar nada entre a câmera e ele, e atravessa a cobertura em que ele está
		--    encostado (a câmera vê por cima/ao lado dela).
		local skip = math.max((base - cameraCFrame.Position):Dot(direction), 0)
		local cameraStart = cameraCFrame.Position + direction * skip
		local remaining = weapon.range
		local aimHit: RaycastResult? = nil
		for _ = 1, 3 do
			aimHit = workspace:Raycast(cameraStart, direction * remaining, params)
			local result = aimHit
			if result and blockedNearSelf(result) and not isDamageable(result.Instance) then
				local advance = result.Distance + 0.1
				cameraStart += direction * advance
				remaining -= advance
				aimHit = nil
				if remaining <= 0 then
					break
				end
			else
				break
			end
		end
		local aimPoint = if aimHit then aimHit.Position else cameraStart + direction * math.max(remaining, 0)

		-- 2) Raio da arma até o ponto mirado: coberturas no caminho bloqueiam. A origem é
		--    escolhida no primeiro projétil (todos saem do mesmo cano): a primeira que não
		--    bate na própria cobertura.
		if index == 1 then
			origin = base
			for _, candidate in candidates do
				local toAimPoint = aimPoint - candidate
				if toAimPoint.Magnitude > 0.01 then
					local test = workspace:Raycast(candidate, toAimPoint, params)
					if not blockedNearSelf(test) or (test and isDamageable(test.Instance)) then
						origin = candidate
						break
					end
				end
			end
		end
		local toAim = aimPoint - origin
		local shotDirection = if toAim.Magnitude > 0.01 then toAim.Unit else direction
		local hit = workspace:Raycast(origin, shotDirection * weapon.range, params)
		local position = if hit then hit.Position else origin + shotDirection * weapon.range
		local part = if hit and hit.Instance:IsA("BasePart") then hit.Instance else nil
		table.insert(hits, {
			position = position,
			normal = if hit then hit.Normal else nil,
			part = part,
			onTarget = isDamageable(part),
		})
	end

	local payload = {}
	for _, hit in hits do
		table.insert(payload, { position = hit.position, part = hit.part })
	end
	remotes.Fire:FireServer({ slot = slot, origin = origin, hits = payload })

	bloom = math.min(bloom + weapon.bloomPerShot, weapon.bloomMax)
	local recoilScale = (if Locomotion.isAiming() then 0.6 else 1) * (1 - stat("Stability"))
	CameraController.addRecoil(
		math.rad(weapon.recoil) * recoilScale,
		math.rad((math.random() - 0.5) * weapon.recoil * 0.4) * recoilScale
	)

	local muzzle = muzzlePosition(character, origin)
	WeaponEffects.muzzleFlash(muzzle, cameraCFrame.LookVector)
	for _, hit in hits do
		WeaponEffects.tracer(muzzle, hit.position)
		if hit.part then
			WeaponEffects.impact(hit.position, hit.normal, hit.onTarget)
		end
	end

	for _, callback in shotListeners do
		task.spawn(callback, weapon, hits)
	end
end

---------------------------------------------------------------------------
-- Sincronização com o servidor
---------------------------------------------------------------------------

local function loadAmmo()
	ammo = {}
	for _, slot in WEAPON_SLOTS do
		local mag = player:GetAttribute("TU_Mag_" .. slot)
		local reserve = player:GetAttribute("TU_Reserve_" .. slot)
		if typeof(mag) == "number" and typeof(reserve) == "number" then
			ammo[slot] = { mag = mag, reserve = if reserve < 0 then math.huge else reserve }
		end
	end
	cancelReload()
end

local function readActiveFromCharacter()
	local character = player.Character
	if not character then
		return
	end
	local slot = character:GetAttribute(CombatConfig.ActiveSlotAttribute)
	if typeof(slot) == "string" then
		activeSlot = slot
	else
		activeSlot = nil
	end
	applyAimZoom()
end

local function onCharacter(character: Model)
	activeSlot = nil
	cancelReload()
	bloom = 0
	character:GetAttributeChangedSignal(CombatConfig.ActiveSlotAttribute):Connect(function()
		local slot = character:GetAttribute(CombatConfig.ActiveSlotAttribute)
		-- O servidor manda a arma ativa quando nasce ou quando o inventário muda;
		-- trocas pedidas por nós já foram aplicadas localmente.
		if slot ~= activeSlot then
			readActiveFromCharacter()
		end
	end)
	readActiveFromCharacter()
end

---------------------------------------------------------------------------
-- Atualização
---------------------------------------------------------------------------

local function step(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local weapon = CombatClient.getWeapon()
	local now = os.clock()

	if weapon then
		-- Fecha logo depois de cada disparo, de forma exponencial (suave); nas automáticas
		-- cada tiro abre de novo antes de fechar tudo, num "pulso" contínuo.
		bloom *= math.exp(-weapon.bloomRecovery * dt)
	end
	local shellAt = nextShellAt
	if shellAt and weapon and weapon.shellReload then
		if now >= shellAt then
			loadShell(weapon)
		end
	else
		local untilTime = reloadUntil
		if untilTime and now >= untilTime then
			finishReload()
		end
	end

	local triggerDown = Input.isDown("Fire") and not InventoryMenu.isOpen()
	local pending = pendingShot
	if pending and now - pending > 0.25 then
		pendingShot = nil
	end

	local state = Locomotion.getState()
	local canAct = character ~= nil
		and humanoid ~= nil
		and root ~= nil
		and humanoid.Health > 0
		and weapon ~= nil
		and (state == "Default" or state == "Cover")
		and not InventoryMenu.isOpen()

	if canAct and weapon and character and root then
		local slot = activeSlot :: string
		local entry = ammo[slot]
		local wantsShot = if weapon.automatic then triggerDown else pendingShot ~= nil
		-- Escopeta: atirar com cartucho no pente interrompe a recarga
		if wantsShot and entry and reloadUntil and weapon.shellReload and entry.mag > 0 then
			cancelReload()
		end
		if wantsShot and entry then
			if entry.mag <= 0 then
				pendingShot = nil
				CombatClient.reload()
			elseif not reloadUntil and now >= readyAt and now - lastShot >= shotInterval(weapon) then
				pendingShot = nil
				fire(weapon, character, root)
				if entry.mag <= 0 then
					-- Recarrega sozinho ao esvaziar o pente
					task.delay(0.15, CombatClient.reload)
				end
			end
		end
	end

	Locomotion.setFiring(canAct and (triggerDown or now - lastShot < 0.5))
	WeaponPose.setLocalRaised(canAct and (Locomotion.isAiming() or triggerDown or now - lastShot < 0.6))
end

function CombatClient.start()
	local folder = ReplicatedStorage:WaitForChild(CombatConfig.RemotesFolder)
	for key, name in CombatConfig.Remotes do
		remotes[key] = folder:WaitForChild(name) :: RemoteEvent
	end

	for action, inputs in CombatConfig.Keys do
		Input.bind(action, inputs)
	end
	Input.onPressed("Fire", function()
		if not InventoryMenu.isOpen() then
			pendingShot = os.clock()
		end
	end)
	Input.onPressed("Reload", CombatClient.reload)
	Input.onPressed("Weapon1", function()
		CombatClient.switchTo("Primary1")
	end)
	Input.onPressed("Weapon2", function()
		CombatClient.switchTo("Primary2")
	end)
	Input.onPressed("Weapon3", function()
		CombatClient.switchTo("Secondary")
	end)
	Input.onPressed("NextWeapon", nextWeapon)

	player:GetAttributeChangedSignal(CombatConfig.AmmoVersionAttribute):Connect(loadAmmo)
	loadAmmo()
	InventoryState.onChanged(applyAimZoom)

	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	remotes.HitConfirm.OnClientEvent:Connect(function(reports: { HitReport })
		for _, callback in confirmListeners do
			task.spawn(callback, reports)
		end
	end)

	remotes.ShotFx.OnClientEvent:Connect(function(shooter: Model?, origin: Vector3, ends: { Vector3 })
		if typeof(origin) ~= "Vector3" or typeof(ends) ~= "table" then
			return
		end
		local from = origin
		if shooter then
			local weapons = shooter:FindFirstChild("TU_Weapons")
			local slot = shooter:GetAttribute(CombatConfig.ActiveSlotAttribute)
			local model = if weapons and typeof(slot) == "string" then weapons:FindFirstChild(slot) else nil
			local muzzle = if model then model:FindFirstChild("Muzzle", true) else nil
			if muzzle and muzzle:IsA("Attachment") then
				from = muzzle.WorldPosition
			end
		end
		for _, position in ends do
			if typeof(position) == "Vector3" then
				WeaponEffects.tracer(from, position)
			end
		end
	end)

	-- Depois da câmera e do movimento (Locomotion usa Camera + 1)
	RunService:BindToRenderStep("TheUnionCombat", Enum.RenderPriority.Camera.Value + 2, step)
end

return CombatClient
