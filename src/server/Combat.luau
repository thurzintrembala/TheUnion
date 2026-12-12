--!strict
-- Combate no servidor: arma ativa, munição, recarga e validação dos acertos.
--
-- O cliente faz o raycast (resposta imediata) e manda o que acertou. O servidor confere
-- arma ativa, cadência, munição, distância, origem e linha de visão, calcula o dano
-- (queda por distância, cabeça, crítico, stats do jogador) e aplica com Damageable.
-- Só modelos com escudo configurado (atributo TU_MaxShield) e que não são jogadores
-- recebem dano por enquanto (sem fogo amigo / PvP).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))
local Damageable = require(script.Parent:WaitForChild("Damageable"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))
local PlayerStats = require(script.Parent:WaitForChild("PlayerStats"))
local TalentRuntime = require(script.Parent:WaitForChild("TalentRuntime"))

type Weapon = WeaponConfig.Weapon

type Ammo = { mag: number, reserve: number, uid: string }

type CombatState = {
	active: string?,
	activeUid: string?, -- cópia da arma na mão (efeitos: entrar/sair da mão)
	ammo: { [string]: Ammo },
	lastShot: number,
	lastShell: number, -- último cartucho colocado (recarga cartucho a cartucho)
	readyAt: number, -- não atira antes disso (recarga, troca de arma)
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
	target: Model,
}

local Combat = {}

local WEAPON_SLOTS = { "Primary1", "Primary2", "Secondary" }

local states: { [Player]: CombatState } = {}
local remotes: { [string]: RemoteEvent } = {}
local hitListeners: { (Player, HitReport) -> () } = {}

-- Números finais da arma num slot (modelo + rolagem) e os stats que ela dá na mão.
local function weaponIn(player: Player, slot: string): (Weapon?, { [string]: number })
	local item, roll = Inventory.getEquippedWeapon(player, slot)
	if not item then
		return nil, {}
	end
	return WeaponRolls.resolve(item, roll)
end

-- Stats do jogador somados aos da arma na mão (os stats de arma só valem com ela na mão)
-- e aos buffs temporários dos efeitos.
local function statsWith(player: Player, weaponStats: { [string]: number }): { [string]: number }
	local extra = table.clone(weaponStats)
	for key, value in TalentRuntime.getBuffs(player) do
		extra[key] = (extra[key] or 0) + value
	end
	return WeaponRolls.combine(PlayerStats.get(player), extra)
end

local function publishAmmo(player: Player, state: CombatState)
	for _, slot in WEAPON_SLOTS do
		local ammo = state.ammo[slot]
		player:SetAttribute("TU_Mag_" .. slot, if ammo then ammo.mag else nil)
		player:SetAttribute(
			"TU_Reserve_" .. slot,
			if ammo then (if ammo.reserve == math.huge then -1 else ammo.reserve) else nil
		)
	end
	local version = player:GetAttribute(CombatConfig.AmmoVersionAttribute)
	player:SetAttribute(CombatConfig.AmmoVersionAttribute, (if typeof(version) == "number" then version else 0) + 1)
end

local function setActive(player: Player, state: CombatState, slot: string?)
	local previous, previousUid = state.active, state.activeUid
	local uid: string? = nil
	if slot then
		uid = select(3, Inventory.getEquippedWeapon(player, slot))
	end
	state.active = slot
	state.activeUid = uid
	if previous ~= slot or previousUid ~= uid then
		-- Sair da mão: só se a arma anterior ainda está no slot dela (senão foi guardada)
		if previous and previousUid then
			local _, _, stillThere = Inventory.getEquippedWeapon(player, previous)
			if stillThere == previousUid then
				TalentRuntime.emitSlot(player, previous, false, "onUnequip")
			end
		end
		if slot and uid then
			TalentRuntime.emitSlot(player, slot, true, "onEquip")
		end
	end
	local character = player.Character
	if character then
		local weapon = if slot then weaponIn(player, slot) else nil
		character:SetAttribute(CombatConfig.ActiveSlotAttribute, slot)
		character:SetAttribute(CombatConfig.ActiveClassAttribute, if weapon then weapon.class else nil)
	end
end

-- Confere armas equipadas x munição. Arma nova (ou trocada) começa cheia.
local function reconcile(player: Player, resetAll: boolean)
	local state = states[player]
	if not state then
		return
	end
	local changed = resetAll
	for _, slot in WEAPON_SLOTS do
		local _, _, uid = Inventory.getEquippedWeapon(player, slot)
		local weapon = weaponIn(player, slot)
		local ammo = state.ammo[slot]
		if not uid or not weapon then
			if ammo then
				state.ammo[slot] = nil
				changed = true
			end
		elseif resetAll or not ammo or ammo.uid ~= uid then
			state.ammo[slot] = { mag = weapon.magSize, reserve = weapon.reserve, uid = uid }
			changed = true
		elseif ammo.mag > weapon.magSize then
			-- O pente da mesma arma diminuiu (bancada): corta o excedente para a reserva
			ammo.reserve += ammo.mag - weapon.magSize
			ammo.mag = weapon.magSize
			changed = true
		end
	end
	local active = state.active
	if not active or not state.ammo[active] then
		active = nil
		for _, slot in WEAPON_SLOTS do
			if state.ammo[slot] then
				active = slot
				break
			end
		end
	end
	setActive(player, state, active)
	if changed then
		publishAmmo(player, state)
	end
end

local function findDamageable(part: Instance): Model?
	local current: Instance? = part
	while current and current ~= workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function lineOfSightClear(origin: Vector3, target: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local offset = target - origin
	local hit = workspace:Raycast(origin, offset, params)
	-- Folga no fim do trajeto (o ponto fica na superfície da parte atingida)
	return hit == nil or hit.Distance >= offset.Magnitude - 1.5
end

local function onFire(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local state = states[player]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not state or not character or not root or not Damageable.isAlive(character) then
		return
	end
	local data = payload :: { [string]: unknown }

	local slot = state.active
	if data.slot ~= slot or not slot then
		return
	end
	local weapon, weaponStats = weaponIn(player, slot)
	local ammo = state.ammo[slot]
	if not weapon or not ammo then
		return
	end

	local now = os.clock()
	if now < state.readyAt - 0.25 then
		return
	end
	local stats = statsWith(player, weaponStats)
	local rpm = weapon.rpm * (1 + (stats.RateOfFire or 0))
	if now - state.lastShot < (60 / rpm) * CombatConfig.RateSlack then
		return
	end
	if ammo.mag <= 0 then
		return
	end

	local origin = data.origin
	if typeof(origin) ~= "Vector3" or (origin - root.Position).Magnitude > CombatConfig.OriginTolerance then
		return
	end

	state.lastShot = now
	ammo.mag -= 1
	TalentRuntime.emit(player, slot, "onFire")
	-- Os efeitos podem ter dado buffs no disparo
	stats = statsWith(player, weaponStats)

	local hits = data.hits
	local ends: { Vector3 } = {}
	local reports: { HitReport } = {}
	if typeof(hits) == "table" then
		local count = 0
		for _, entry in hits :: { unknown } do
			count += 1
			if count > weapon.pellets then
				break
			end
			if typeof(entry) ~= "table" then
				continue
			end
			local hit = entry :: { [string]: unknown }
			local position = hit.position
			if typeof(position) ~= "Vector3" then
				continue
			end
			local distance = (position - origin).Magnitude
			if distance > weapon.range + 5 then
				continue
			end
			table.insert(ends, position)

			local part = hit.part
			if typeof(part) ~= "Instance" or not (part :: Instance):IsA("BasePart") then
				continue
			end
			local basePart = part :: BasePart
			local target = findDamageable(basePart)
			if not target or target == character or Players:GetPlayerFromCharacter(target) then
				continue
			end
			if target:GetAttribute(StatsConfig.MaxShieldAttribute) == nil or not Damageable.isAlive(target) then
				continue
			end
			if (basePart.Position - position).Magnitude > basePart.Size.Magnitude / 2 + CombatConfig.HitTolerance then
				continue
			end
			if not lineOfSightClear(origin, position, { character, target }) then
				continue
			end

			local headshot = basePart.Name == "Head"
			local crit = math.random() < (stats.CritChance or 0)
			local amount = weapon.damage
				* WeaponConfig.falloff(weapon, distance)
				* (1 + (stats.WeaponDamage or 0))
			if headshot then
				amount *= weapon.headshotMultiplier + (stats.HeadshotDamage or 0)
			end
			if crit then
				amount *= 1 + (stats.CritDamage or 0)
			end
			-- Dano ao escudo / à vida, conforme o alvo ainda tem escudo
			local targetShield = Damageable.getShield(target)
			amount *= 1 + (if targetShield > 0 then (stats.DamageToShield or 0) else (stats.DamageToHealth or 0))
			-- Efeitos da arma
			amount *= TalentRuntime.damageMultiplier(player, slot, {
				target = target,
				distance = distance,
				headshot = headshot,
				crit = crit,
				targetShield = targetShield,
			})
			amount = math.floor(amount + 0.5)

			local result = Damageable.apply(target, amount)
			local report: HitReport = {
				position = position,
				amount = amount,
				crit = crit,
				headshot = headshot,
				shieldDamage = result.shieldDamage,
				healthDamage = result.healthDamage,
				shieldBroken = result.shieldBroken,
				killed = result.killed,
				target = target,
			}
			table.insert(reports, report)
			TalentRuntime.emit(player, slot, "onHit", report)
			if report.killed then
				TalentRuntime.emit(player, slot, "onKill", report)
			end
			for _, callback in hitListeners do
				task.spawn(callback, player, report)
			end
		end
	end

	if #reports > 0 then
		remotes.HitConfirm:FireClient(player, reports)
	end
	-- Traçantes para os outros jogadores
	for _, other in Players:GetPlayers() do
		if other ~= player then
			remotes.ShotFx:FireClient(other, character, origin, ends)
		end
	end
end

local function onReload(player: Player, value: unknown)
	local state = states[player]
	if not state or typeof(value) ~= "string" or value ~= state.active then
		return
	end
	local slot = value :: string
	local weapon, weaponStats = weaponIn(player, slot)
	local ammo = state.ammo[slot]
	if not weapon or not ammo or ammo.mag >= weapon.magSize or ammo.reserve <= 0 then
		return
	end
	local reloadSpeed = 1 + (statsWith(player, weaponStats).ReloadSpeed or 0)
	local now = os.clock()
	if now < state.readyAt then
		return
	end
	if weapon.shellReload then
		-- Um cartucho por pedido, no ritmo da arma (com folga para a latência). Não bloqueia
		-- o disparo: atirar interrompe a recarga.
		if now - state.lastShell < (weapon.shellTime or 0.5) / reloadSpeed * 0.6 then
			return
		end
		state.lastShell = now
		ammo.reserve -= 1
		ammo.mag += 1
		TalentRuntime.emit(player, slot, "onReload")
		return
	end
	local needed = weapon.magSize - ammo.mag
	local taken = math.min(needed, ammo.reserve)
	ammo.reserve -= taken
	ammo.mag += taken
	state.readyAt = now + weapon.reloadTime / reloadSpeed * 0.8
	TalentRuntime.emit(player, slot, "onReload")
end

local function onSwitch(player: Player, value: unknown)
	local state = states[player]
	if not state or typeof(value) ~= "string" then
		return
	end
	local slot = value :: string
	if not state.ammo[slot] or slot == state.active then
		return
	end
	local weapon = weaponIn(player, slot)
	if not weapon then
		return
	end
	setActive(player, state, slot)
	state.readyAt = os.clock() + weapon.swapTime * 0.6
end

-- Repõe a reserva de todas as armas equipadas (caixa de munição). O pente não muda.
-- Retorna se alguma arma ganhou munição.
function Combat.refillReserve(player: Player): boolean
	local state = states[player]
	if not state then
		return false
	end
	local changed = false
	for slot, ammo in state.ammo do
		local weapon = weaponIn(player, slot)
		if weapon and ammo.reserve < weapon.reserve then
			ammo.reserve = weapon.reserve
			changed = true
		end
	end
	if changed then
		publishAmmo(player, state)
	end
	return changed
end

-- Chamado a cada acerto validado (o campo de tiro usa para medir TTK).
function Combat.onHit(callback: (Player, HitReport) -> ())
	table.insert(hitListeners, callback)
end

function Combat.start()
	local folder = Instance.new("Folder")
	folder.Name = CombatConfig.RemotesFolder
	for key, name in CombatConfig.Remotes do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		remotes[key] = remote
	end
	folder.Parent = ReplicatedStorage

	remotes.Fire.OnServerEvent:Connect(onFire)
	remotes.Reload.OnServerEvent:Connect(onReload)
	remotes.Switch.OnServerEvent:Connect(onSwitch)

	Inventory.onChanged(function(player)
		reconcile(player, false)
	end)

	local function watch(player: Player)
		states[player] = { active = nil, activeUid = nil, ammo = {}, lastShot = 0, lastShell = 0, readyAt = 0 }
		player.CharacterAdded:Connect(function()
			local state = states[player]
			if state then
				state.active = nil
				state.activeUid = nil
				state.readyAt = 0
			end
			reconcile(player, true)
		end)
		reconcile(player, true)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return Combat
