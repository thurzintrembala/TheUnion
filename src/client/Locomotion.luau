--!strict
-- Máquina de estados do movimento do jogador local.
--
--   Default  andar, correr, mirar (corpo vira para a câmera ao mirar)
--   Roll     rolamento/esquiva na direção do movimento
--   Travel   correndo curvado até um ponto de cobertura (entrada ou cobertura a cobertura)
--   Cover    encostado: deslizar, espiar/mirar, contornar cantos, transpor, sair
--   Vault    pulando por cima de uma cobertura baixa
--
-- Botão de cobertura (Espaço / A):
--   fora da cobertura     apertar = correr até a cobertura mirada ou a mais próxima
--   na cobertura, tocar   = contornar a quina (se empurrando para a borda),
--                           transpor (se empurrando contra uma cobertura baixa) ou sair
--   na cobertura, segurar = correr até a cobertura apontada pela câmera

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local StatsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StatsConfig"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local CoverQuery = require(script.Parent:WaitForChild("CoverQuery"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Input = require(script.Parent:WaitForChild("Input"))
local Pose = require(script.Parent:WaitForChild("Pose"))

type Spot = CoverQuery.Spot
type VaultPlan = CoverQuery.VaultPlan
type State = "Default" | "Roll" | "Travel" | "Cover" | "Vault"

local MoveCfg = MovementConfig.Movement
local RollCfg = MovementConfig.Roll
local CoverCfg = MovementConfig.Cover

local Locomotion = {}

local player = Players.LocalPlayer

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local rootHeight = 3

local state: State = "Default"
local aiming = false
local sprinting = false
local aimBlocked = false -- rolar dispensa a mira até o botão ser solto e apertado de novo
local firing = false -- o combate avisa quando está atirando (cancela a corrida)
local moveVel = Vector3.zero -- velocidade horizontal com peso (acelera e freia)
local coverSlide = 0 -- deslize lateral na cobertura, também com aceleração

-- Rolamento
local rollStart = -math.huge
local rollStartServer = 0
local rollDir = Vector3.new(0, 0, -1)

-- Corrida até a cobertura
local travelPoints: { Vector3 } = {}
local travelIndex = 1
local travelSpot: Spot? = nil
local travelDeadline = 0
local travelCheckTime = 0
local travelCheckPos = Vector3.zero

-- Cobertura
local cover: Spot? = nil
local coverSide = 1 -- lado (na tangente) para onde o personagem está virado
local coverEdge = 0 -- -1/1 se está na borda daquele lado
local coverLean = 0 -- -1/1 espiando para a esquerda/direita da câmera
local backHold = 0
-- Sair segurando "para trás" só vale depois de soltar essa direção uma vez desde que
-- entrou na cobertura. Ao contornar uma quina, a tecla que levava ao longo da parede
-- passa a apontar para longe da nova face; sem isso, o personagem saía na hora.
local exitArmed = false
local pressTime: number? = nil -- quando o botão de cobertura foi apertado dentro da cobertura

-- Transpor
local vaultStart = 0
local vaultFrom = Vector3.zero
local vaultPlan: VaultPlan? = nil
local vaultFacing = Vector3.new(0, 0, -1)
local vaultStartServer = 0
local vaultGroups: { [BasePart]: string } = {} -- grupo de colisão original de cada parte
local vaultCheck: { at: number, ok: boolean, part: BasePart? } = { at = 0, ok = false, part = nil }

-- Alvo de cobertura (marcador)
local target: Spot? = nil
local targetRefresh = 0
local cornerTarget: Spot? = nil -- onde vai parar ao contornar a quina (marcador)
local cornerRefresh = 0
local refreshTarget: (r: BasePart) -> () -- definida mais abaixo

-- Replicação
local stateRemote: RemoteEvent? = nil
local lastSent = ""

---------------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------------

local function sign(x: number): number
	return if x > 0 then 1 elseif x < 0 then -1 else 0
end

local function yawOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

local function face(direction: Vector3, dt: number, speed: number?)
	local r = root
	if not r then
		return
	end
	local flat = CoverQuery.flat(direction)
	if flat.Magnitude < 0.01 then
		return
	end
	local currentYaw = yawOf(r.CFrame.LookVector)
	local targetYaw = yawOf(flat)
	local delta = (targetYaw - currentYaw + math.pi) % (2 * math.pi) - math.pi
	local newYaw = currentYaw + delta * (1 - math.exp(-(speed or MoveCfg.TurnSpeed) * dt))
	r.CFrame = CFrame.new(r.Position) * CFrame.Angles(0, newYaw, 0)
end

local function groundY(): number
	local r = root :: BasePart
	return r.Position.Y - rootHeight
end

-- Entrada de movimento convertida para o mundo, relativa à câmera.
local function worldMove(): Vector3
	local input = Input.getMoveVector()
	local forward, right = CameraController.getFlatBasis()
	return right * input.X + forward * input.Y
end

-- Multiplicador de velocidade pelo stat "Velocidade de movimento".
local function speedFactor(): number
	return 1 + StatsConfig.read(player, "MoveSpeed")
end

local function onGround(): boolean
	local h = humanoid
	return h ~= nil and h.FloorMaterial ~= Enum.Material.Air
end

---------------------------------------------------------------------------
-- Transições
---------------------------------------------------------------------------

local function setState(newState: State)
	-- Ao voltar a andar, parte da velocidade atual (sair do rolamento ou do salto
	-- mantém o embalo em vez de parar seco).
	local r = root
	if newState == "Default" and state ~= "Default" and r then
		local flat = CoverQuery.flat(r.AssemblyLinearVelocity)
		moveVel = if flat.Magnitude > MoveCfg.SprintSpeed then flat.Unit * MoveCfg.SprintSpeed else flat
	end
	coverSlide = 0
	state = newState
	pressTime = nil
	backHold = 0
	coverLean = 0
end

local function enterCover(spot: Spot)
	cover = spot
	coverEdge = 0
	local _, camRight = CameraController.getFlatBasis()
	local t = CoverQuery.tangent(spot.normal)
	local side = sign(t:Dot(camRight) * CameraController.getShoulder())
	coverSide = if side == 0 then 1 else side
	setState("Cover")
	exitArmed = false
end

local function exitCover()
	cover = nil
	setState("Default")
end

local function startTravel(spot: Spot, via: { Vector3 }?)
	local r = root
	if not r then
		return
	end
	travelPoints = {}
	if via then
		for _, point in via do
			table.insert(travelPoints, point)
		end
	end
	table.insert(travelPoints, spot.position)
	travelIndex = 1
	travelSpot = spot

	local total = 0
	local from = r.Position
	for _, point in travelPoints do
		total += (CoverQuery.flat(point) - CoverQuery.flat(from)).Magnitude
		from = point
	end
	if total < CoverCfg.TravelArriveRadius then
		enterCover(spot)
		return
	end

	local now = os.clock()
	travelDeadline = now + total / MoveCfg.CoverRunSpeed * 1.6 + 0.6
	travelCheckTime = now
	travelCheckPos = r.Position
	cover = nil
	setState("Travel")
end

local function tryRoll()
	local r = root
	if not r or not onGround() then
		return
	end
	local now = os.clock()
	if now - rollStart < RollCfg.Cooldown then
		return
	end
	if state == "Vault" then
		return
	end

	local move = worldMove()
	local dir = if move.Magnitude > 0.2 then move.Unit else CoverQuery.flat(r.CFrame.LookVector).Unit

	-- Na cobertura, não rola para dentro da parede
	local spot = cover
	if state == "Cover" and spot then
		local into = dir:Dot(spot.normal)
		if into < 0 then
			dir -= spot.normal * into
		end
		if dir.Magnitude < 0.3 then
			dir = CoverQuery.tangent(spot.normal) * coverSide
		end
		dir = dir.Unit
	end

	cover = nil
	aimBlocked = true
	rollDir = dir
	rollStart = now
	rollStartServer = workspace:GetServerTimeNow()
	setState("Roll")
end

local function startVault(plan: VaultPlan, spot: Spot)
	local r = root
	local h = humanoid
	if not r or not h then
		return
	end
	vaultPlan = plan
	vaultFrom = r.Position
	vaultStart = os.clock()
	vaultStartServer = workspace:GetServerTimeNow()
	vaultFacing = -spot.normal
	-- Sem colisão com o cenário enquanto passa por cima (grupo de colisão criado pelo
	-- servidor): senão a física empurra o corpo para fora do obstáculo e ele treme.
	vaultGroups = {}
	local character = r.Parent
	if character then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				vaultGroups[part] = part.CollisionGroup
				part.CollisionGroup = MovementConfig.VaultCollisionGroup
			end
		end
	end
	cover = nil
	h:ChangeState(Enum.HumanoidStateType.Physics)
	setState("Vault")
end

-- Toque rápido no botão de cobertura enquanto encostado.
local function coverTap()
	local r = root
	local spot = cover
	if not r or not spot then
		return
	end
	local move = worldMove()
	local t = CoverQuery.tangent(spot.normal)
	local lateral = move:Dot(t)

	-- Contornar a quina
	if coverEdge ~= 0 and lateral * coverEdge > 0.3 then
		local around = CoverQuery.aroundCorner(r.Position, spot.normal, coverEdge, groundY(), rootHeight)
		if around then
			local stepOut = r.Position + t * coverEdge * (CoverCfg.EdgeProbe + CoverCfg.Standoff + CoverCfg.CornerStepOut)
			startTravel(around, { stepOut })
			return
		end
	end

	-- Transpor (mureta baixa ou obstáculo até um pouco mais alto que o personagem)
	if move:Dot(-spot.normal) > 0.5 then
		local plan = CoverQuery.planVault(spot, rootHeight)
		if plan then
			startVault(plan, spot)
			return
		end
	end

	exitCover()
end

local function onCoverPressed()
	local r = root
	if not r or not humanoid or humanoid.Health <= 0 then
		return
	end
	if state == "Default" then
		refreshTarget(r)
		local spot = target
		if spot then
			startTravel(spot)
		end
	elseif state == "Travel" then
		-- Apertar de novo cancela a corrida
		travelSpot = nil
		setState("Default")
	elseif state == "Cover" then
		pressTime = os.clock()
	end
end

local function onCoverReleased()
	if state == "Cover" and pressTime then
		pressTime = nil
		coverTap()
	end
end

---------------------------------------------------------------------------
-- Atualização por estado
---------------------------------------------------------------------------

local function updateDefault(dt: number, h: Humanoid, r: BasePart)
	local move = worldMove()
	sprinting = Input.isDown("Sprint") and not aiming and not firing and move.Magnitude > 0.5
	local speed = (if aiming then MoveCfg.AimWalkSpeed elseif sprinting then MoveCfg.SprintSpeed else MoveCfg.WalkSpeed)
		* speedFactor()

	local wantsMove = move.Magnitude > 0.05
	local currentSpeed = moveVel.Magnitude

	if aiming or firing then
		-- Mirando: o corpo olha para a mira e o movimento é livre em qualquer direção
		-- (strafe). A velocidade persegue o alvo com aceleração constante.
		local targetVel = if wantsMove then move * speed else Vector3.zero
		local rate = if targetVel.Magnitude < currentSpeed - 0.1
			then MoveCfg.Deceleration
			else MoveCfg.Acceleration
		local delta = targetVel - moveVel
		local maxStep = rate * dt
		moveVel = if delta.Magnitude <= maxStep then targetVel else moveVel + delta.Unit * maxStep
		local forward = CameraController.getFlatBasis()
		face(forward, dt, MoveCfg.TurnSpeed * 2.5)
	else
		-- Sem mirar, o movimento segue a direção do corpo (rumo): o rumo gira de forma
		-- suave até a direção pedida e a velocidade vai sempre para onde o corpo olha.
		-- Assim a direção muda junto com a animação, sem deslizar de lado.
		local heading = if currentSpeed > 0.3
			then moveVel / currentSpeed
			else CoverQuery.flat(r.CFrame.LookVector).Unit
		local targetSpeed = if wantsMove then speed else 0
		if wantsMove then
			local desired = move.Unit
			local angle = math.acos(math.clamp(heading:Dot(desired), -1, 1))
			if angle > MoveCfg.ReverseAngle and currentSpeed > MoveCfg.ReverseSpeed then
				-- Inverter a direção: freia até quase parar antes de virar
				targetSpeed = 0
			else
				local turnRate = if sprinting then MoveCfg.TurnSpeed * 0.7 else MoveCfg.TurnSpeed
				if currentSpeed <= MoveCfg.ReverseSpeed then
					turnRate *= 2 -- parado ou quase: gira no lugar mais rápido
				end
				local step = math.max(angle * (1 - math.exp(-turnRate * dt)), MoveCfg.MinTurnRate * dt)
				if step >= angle then
					heading = desired
				else
					-- Gira em torno do eixo vertical, para o lado mais curto
					local side = if heading:Cross(desired).Y >= 0 then 1 else -1
					heading = (CFrame.Angles(0, side * step, 0) * heading).Unit
				end
				-- Curvas fechadas perdem um pouco de velocidade (peso)
				targetSpeed *= 1 - MoveCfg.TurnSlowdown * math.clamp(angle / math.pi, 0, 1)
			end
		end
		local rate = if targetSpeed < currentSpeed - 0.1
			then MoveCfg.Deceleration
			elseif sprinting then MoveCfg.SprintAcceleration
			else MoveCfg.Acceleration
		local newSpeed = if targetSpeed > currentSpeed
			then math.min(targetSpeed, currentSpeed + rate * dt)
			else math.max(targetSpeed, currentSpeed - rate * dt)
		moveVel = heading * newSpeed
		if wantsMove or newSpeed > 0.5 then
			-- O corpo acompanha exatamente o rumo
			face(heading, dt, 1000)
		end
	end

	currentSpeed = moveVel.Magnitude
	h.WalkSpeed = currentSpeed
	h:Move(if currentSpeed > 0.01 then moveVel / currentSpeed else Vector3.zero, false)
end

local function updateRoll(dt: number, h: Humanoid)
	local elapsed = os.clock() - rollStart
	if elapsed >= RollCfg.Duration then
		setState("Default")
		return
	end
	-- Sai em impulso (mergulho) e desacelera até levantar; a média dá `Distance`.
	local phase = elapsed / RollCfg.Duration
	local baseSpeed = RollCfg.Distance / RollCfg.Duration
	h.WalkSpeed = baseSpeed * (1.5 - phase)
	h:Move(rollDir, false)
	face(rollDir, dt, 40)
end

local function updateTravel(dt: number, h: Humanoid, r: BasePart)
	local spot = travelSpot
	local now = os.clock()
	if not spot or now > travelDeadline then
		setState("Default")
		return
	end

	local point = travelPoints[travelIndex]
	local offset = CoverQuery.flat(point) - CoverQuery.flat(r.Position)
	local isLast = travelIndex == #travelPoints
	if isLast and offset.Magnitude < CoverCfg.TravelArriveRadius then
		h:Move(Vector3.zero, false)
		enterCover(spot)
		return
	elseif not isLast and offset.Magnitude < 0.9 then
		travelIndex += 1
		return
	end

	-- Preso em algo no caminho?
	if now - travelCheckTime > 0.4 then
		local progress = (r.Position - travelCheckPos).Magnitude
		travelCheckTime = now
		travelCheckPos = r.Position
		if progress < 0.5 then
			local remaining = (CoverQuery.flat(spot.position) - CoverQuery.flat(r.Position)).Magnitude
			if remaining < 2.5 then
				enterCover(spot)
			else
				setState("Default")
			end
			return
		end
	end

	local runSpeed = MoveCfg.CoverRunSpeed * speedFactor()
	h.WalkSpeed = if isLast then math.clamp(offset.Magnitude * 5, 6, runSpeed) else runSpeed
	h:Move(offset.Unit, false)
	face(offset, dt, MoveCfg.TurnSpeed * 1.5)
end

local function updateCover(dt: number, h: Humanoid, r: BasePart)
	local spot = cover
	if not spot then
		exitCover()
		return
	end

	local ground = groundY()
	local waist = Vector3.new(r.Position.X, ground + CoverCfg.WaistHeight, r.Position.Z)
	local probeLength = CoverCfg.Standoff + 1.6

	-- Continua encostado? Atualiza a normal (paredes curvas, várias peças).
	local hit, normal = CoverQuery.probeFace(waist, -spot.normal * probeLength)
	local nudge = Vector3.zero
	if not hit or not normal then
		-- Escorregou um pouco para fora da ponta da face (muro fino, quina): procura a
		-- face logo ao lado e puxa o personagem de volta para ela antes de desistir.
		local tangent = CoverQuery.tangent(spot.normal)
		for _, offset in { 0.6, -0.6, 1.2, -1.2 } do
			hit, normal = CoverQuery.probeFace(waist + tangent * offset, -spot.normal * probeLength)
			if hit and normal then
				nudge = tangent * math.sign(offset)
				break
			end
		end
		if not hit or not normal then
			exitCover()
			return
		end
	end
	spot.normal = spot.normal:Lerp(normal, 1 - math.exp(-20 * dt)).Unit
	spot.part = hit.Instance :: BasePart
	spot.facePoint = hit.Position
	spot.groundY = ground
	spot.low = not CoverQuery.isHigh(r.Position, spot.normal, ground)

	local n = spot.normal
	local t = CoverQuery.tangent(n)
	local _, camRight = CameraController.getFlatBasis()
	local move = worldMove()
	local lateralInput = move:Dot(t)
	local away = move:Dot(n)

	-- Bordas dos dois lados
	local rightOk = CoverQuery.probeFace(waist + t * CoverCfg.EdgeProbe, -n * probeLength) ~= nil
	local leftOk = CoverQuery.probeFace(waist - t * CoverCfg.EdgeProbe, -n * probeLength) ~= nil
	if not rightOk and not leftOk then
		coverEdge = coverSide
	elseif not rightOk then
		coverEdge = 1
	elseif not leftOk then
		coverEdge = -1
	else
		coverEdge = 0
	end

	-- Deslizar ao longo da cobertura
	local lateral = 0
	if math.abs(lateralInput) > 0.2 then
		local dir = sign(lateralInput)
		if dir ~= coverSide then
			coverSide = dir
			CameraController.setShoulder(sign((t * dir):Dot(camRight)))
		end
		local inside = CoverQuery.insideCorner(r.Position, n, dir, ground, rootHeight)
		if inside then
			-- Canto interno: passa a encostar na parede perpendicular
			enterCover(inside)
			coverSide = sign(CoverQuery.tangent(inside.normal):Dot(t * dir))
			if coverSide == 0 then
				coverSide = 1
			end
			return
		end
		local sideOk = if dir > 0 then rightOk else leftOk
		if sideOk then
			lateral = lateralInput
		end
	end

	-- Segurar para trás sai da cobertura
	if away < 0.3 then
		exitArmed = true
	end
	if exitArmed and away > 0.6 and math.abs(lateralInput) < 0.5 then
		backHold += dt
		if backHold >= CoverCfg.ExitHoldTime then
			exitCover()
			return
		end
	else
		backHold = 0
	end

	-- Espiar pela quina (cobertura alta) ao mirar na borda
	coverLean = 0
	if aiming and not spot.low and coverEdge ~= 0 then
		coverLean = sign((t * coverEdge):Dot(camRight))
		CameraController.setShoulder(coverLean)
	end

	-- Mantém encostado: corrige a distância até a face
	local distance = (r.Position - hit.Position):Dot(n)
	local correction = -n * math.clamp((distance - CoverCfg.Standoff) * 3, -1, 1)

	local speedScale = if aiming then 0.7 else 1
	coverSlide += (lateral - coverSlide) * (1 - math.exp(-MoveCfg.CoverAcceleration * dt))
	if lateral == 0 and math.abs(coverSlide) < 0.05 then
		coverSlide = 0
	end
	-- Parado na borda: não deixa o embalo empurrar para fora da cobertura
	if lateral == 0 and coverEdge ~= 0 and sign(coverSlide) == coverEdge then
		coverSlide = 0
	end
	h.WalkSpeed = MoveCfg.CoverMoveSpeed * speedScale * speedFactor()
	h:Move(t * coverSlide + correction + nudge, false)

	if aiming then
		local forward = CameraController.getFlatBasis()
		face(forward, dt, MoveCfg.TurnSpeed * 2)
	else
		-- Ombro encostado na parede, olhando ao longo dela
		face(t * coverSide - n * 0.35, dt)
	end

	-- Segurar o botão com uma cobertura na mira = ir para ela
	if pressTime and os.clock() - pressTime >= CoverCfg.HoldTime then
		local nextSpot = target
		if nextSpot then
			pressTime = nil
			startTravel(nextSpot)
		end
	end
end

-- Pontos-chave da trajetória do HumanoidRootPart ao transpor (tempo 0..1 e posição).
local function vaultKeys(plan: VaultPlan, from: Vector3, n: Vector3): { { t: number, p: Vector3 } }
	local nearFlat = CoverQuery.flat(plan.nearFace)
	local farFlat = CoverQuery.flat(plan.farFace)
	local function at(flat: Vector3, y: number): Vector3
		return Vector3.new(flat.X, y, flat.Z)
	end
	if plan.height > CoverCfg.MantleHeight then
		-- Escalar: sobe colado à parede com as mãos no topo, passa o corpo agachado por
		-- cima e desce do outro lado.
		return {
			{ t = 0, p = from },
			{ t = 0.18, p = at(nearFlat + n * 0.9, from.Y + 0.6) },
			{ t = 0.42, p = at(nearFlat + n * 0.7, plan.topY - 0.2) },
			{ t = 0.62, p = at(nearFlat:Lerp(farFlat, 0.5), plan.topY + 1.35) },
			{ t = 0.78, p = at(farFlat - n * 0.3, plan.topY + 1.2) },
			{ t = 1, p = plan.land },
		}
	end
	-- Saltar apoiado: mão no topo, corpo passa de lado e aterrissa embalado.
	return {
		{ t = 0, p = from },
		{ t = 0.3, p = at(nearFlat + n * 0.3, plan.topY + 0.95) },
		{ t = 0.58, p = at(farFlat - n * 0.2, plan.topY + 1.3) },
		{ t = 1, p = plan.land },
	}
end

-- Catmull-Rom pelos pontos-chave (curva suave que passa por todos eles).
local function samplePath(keys: { { t: number, p: Vector3 } }, phase: number): Vector3
	local count = #keys
	local i = 1
	while i < count - 1 and phase > keys[i + 1].t do
		i += 1
	end
	local k1, k2 = keys[i], keys[i + 1]
	local p0 = if i > 1 then keys[i - 1].p else k1.p
	local p3 = if i + 2 <= count then keys[i + 2].p else k2.p
	local p1, p2 = k1.p, k2.p
	local u = math.clamp((phase - k1.t) / math.max(k2.t - k1.t, 1e-3), 0, 1)
	local u2, u3 = u * u, u * u * u
	return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 + (-p0 + 3 * p1 - 3 * p2 + p3) * u3)
end

local function updateVault(dt: number, h: Humanoid, r: BasePart)
	local plan = vaultPlan
	if not plan then
		h:ChangeState(Enum.HumanoidStateType.Freefall)
		setState("Default")
		return
	end
	local duration = CoverQuery.vaultDuration(plan.height)
	local phase = math.clamp((os.clock() - vaultStart) / duration, 0, 1)
	local position = samplePath(vaultKeys(plan, vaultFrom, -vaultFacing), phase)

	local previous = r.Position
	r.CFrame = CFrame.new(position) * CFrame.Angles(0, yawOf(vaultFacing), 0)
	r.AssemblyLinearVelocity = (position - previous) / math.max(dt, 1 / 240)

	if phase >= 1 then
		for part, group in vaultGroups do
			part.CollisionGroup = group
		end
		vaultGroups = {}
		r.AssemblyLinearVelocity = vaultFacing * MoveCfg.WalkSpeed * 0.5
		h:ChangeState(Enum.HumanoidStateType.Freefall)
		vaultPlan = nil
		setState("Default")
	end
end

---------------------------------------------------------------------------
-- Alvo, dicas, câmera e replicação
---------------------------------------------------------------------------

refreshTarget = function(r: BasePart)
	local camera = workspace.CurrentCamera
	if not camera or (state ~= "Default" and state ~= "Cover") then
		target = nil
		return
	end
	local ground = groundY()
	local forward = CameraController.getFlatBasis()
	local move = worldMove()
	local prefer = if move.Magnitude > 0.2 then move else forward

	-- Fora da cobertura, uma cobertura colada no personagem tem prioridade sobre a mirada.
	local close: Spot? = nil
	if state == "Default" and not aiming then
		close = CoverQuery.nearby(r.Position, ground, rootHeight, prefer)
		if close and (CoverQuery.flat(close.position) - CoverQuery.flat(r.Position)).Magnitude > 2.5 then
			close = nil
		end
	end

	-- Na cobertura, o raio da câmera passa pela parede em que o personagem está
	-- encostado (senão ela sempre "tampa" a cobertura para onde ele quer ir).
	local skip = if state == "Cover" then CoverCfg.Standoff + 2.2 else nil
	local spot = close or CoverQuery.fromCamera(camera.CFrame, r.Position, rootHeight, skip)
	if spot and spot ~= close then
		local distance = (CoverQuery.flat(spot.position) - CoverQuery.flat(r.Position)).Magnitude
		-- O caminho sai um pouco afastado da parede atual, para não raspar nela.
		local current = cover
		local from = if state == "Cover" and current then r.Position + current.normal * 0.5 else r.Position
		if state == "Cover" and distance < 3 then
			-- Ignora a própria cobertura em que já está
			spot = nil
		elseif not CoverQuery.pathClear(from, ground, spot) then
			-- Algo no caminho (por exemplo, a mureta em que está encostado)
			spot = nil
		end
	end
	if not spot and state == "Default" and not aiming then
		spot = CoverQuery.nearby(r.Position, ground, rootHeight, prefer)
	end
	target = spot
end

local function hintText(): string
	if state == "Default" then
		return if target then "[Espaço] Cobertura" else ""
	elseif state == "Cover" then
		local spot = cover
		if spot then
			local move = worldMove()
			local lateral = move:Dot(CoverQuery.tangent(spot.normal))
			if coverEdge ~= 0 and lateral * coverEdge > 0.3 then
				return "[Espaço] Contornar"
			elseif move:Dot(-spot.normal) > 0.5 then
				-- O plano de transpor custa alguns raycasts: guardado por 0,15 s
				local now = os.clock()
				if now >= vaultCheck.at or vaultCheck.part ~= spot.part then
					vaultCheck.at = now + 0.15
					vaultCheck.part = spot.part
					vaultCheck.ok = CoverQuery.planVault(spot, rootHeight) ~= nil
				end
				if vaultCheck.ok then
					return "[Espaço] Transpor"
				end
			end
		end
		return if target then "[Segure Espaço] Próxima cobertura" else "[Espaço] Sair da cobertura"
	end
	return ""
end

local function replicate()
	local spot = cover
	local pose = state :: string
	local low = state == "Cover" and spot ~= nil and spot.low
	local plan = vaultPlan
	local vaultHeight = if state == "Vault" and plan then math.floor(plan.height * 10 + 0.5) / 10 else 0
	local key = string.format("%s|%s|%s|%d|%s|%s", pose, tostring(low), tostring(aiming), coverLean, tostring(rollStart), tostring(vaultHeight))

	Pose.setLocal({
		pose = pose,
		low = low,
		aim = aiming,
		lean = coverLean,
		rollStart = if state == "Roll" then rollStartServer else nil,
		vaultStart = if state == "Vault" then vaultStartServer else nil,
		vaultHeight = vaultHeight,
	})

	if key ~= lastSent and stateRemote then
		lastSent = key
		stateRemote:FireServer({ pose = pose, low = low, aim = aiming, lean = coverLean, vaultHeight = vaultHeight })
	end
end

local function step(dt: number)
	local h = humanoid
	local r = root
	if not h or not r or h.Health <= 0 then
		CameraController.update(dt, r)
		return
	end

	if aimBlocked and not Input.isDown("Aim") then
		aimBlocked = false
	end
	aiming = Input.isDown("Aim") and not aimBlocked and (state == "Default" or state == "Cover")
	sprinting = false

	if state == "Default" then
		updateDefault(dt, h, r)
	elseif state == "Roll" then
		updateRoll(dt, h)
	elseif state == "Travel" then
		updateTravel(dt, h, r)
	elseif state == "Cover" then
		updateCover(dt, h, r)
	elseif state == "Vault" then
		updateVault(dt, h, r)
	end

	local now = os.clock()
	if now >= targetRefresh then
		targetRefresh = now + 1 / 30
		refreshTarget(r)
	end
	-- Na borda da cobertura, empurrando para fora: o marcador mostra onde o personagem
	-- vai parar ao contornar a quina.
	local shownTarget = target
	local edgeSpot = cover
	if state == "Cover" and edgeSpot and coverEdge ~= 0 then
		local lateral = worldMove():Dot(CoverQuery.tangent(edgeSpot.normal))
		if lateral * coverEdge > 0.3 then
			if now >= cornerRefresh then
				cornerRefresh = now + 1 / 30
				cornerTarget = CoverQuery.aroundCorner(r.Position, edgeSpot.normal, coverEdge, groundY(), rootHeight)
			end
			shownTarget = cornerTarget or shownTarget
		else
			cornerTarget = nil
		end
	else
		cornerTarget = nil
	end
	if shownTarget and (state == "Default" or state == "Cover") then
		-- Base do marcador no chão, logo à frente da face da cobertura
		local face = shownTarget.facePoint + shownTarget.normal * 0.35
		Hud.setTarget(Vector3.new(face.X, shownTarget.groundY, face.Z), r)
	else
		Hud.setTarget(nil)
	end
	Hud.setHint(hintText())

	local spot = cover
	CameraController.setMode({
		aiming = aiming,
		sprinting = sprinting or state == "Travel",
		inCover = state == "Cover",
		lowCover = state == "Cover" and spot ~= nil and spot.low,
	})
	CameraController.update(dt, r)

	replicate()
end

---------------------------------------------------------------------------
-- Ciclo de vida
---------------------------------------------------------------------------

-- Consultas usadas pelo combate.
function Locomotion.getState(): string
	return state
end

function Locomotion.isAiming(): boolean
	return aiming
end

function Locomotion.isSprinting(): boolean
	return sprinting
end

function Locomotion.isInLowCover(): boolean
	local spot = cover
	return state == "Cover" and spot ~= nil and spot.low
end

-- Se está se movendo (para a dispersão da arma).
function Locomotion.isMoving(): boolean
	local r = root
	return r ~= nil and CoverQuery.flat(r.AssemblyLinearVelocity).Magnitude > 2
end

function Locomotion.setFiring(value: boolean)
	firing = value
end

local function onCharacter(newCharacter: Model)
	local h = newCharacter:WaitForChild("Humanoid") :: Humanoid
	local r = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart
	humanoid = h
	root = r

	rootHeight = if h.RigType == Enum.HumanoidRigType.R15 then h.HipHeight + r.Size.Y / 2 else 3
	h.AutoRotate = false
	if not MoveCfg.AllowJump then
		h:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end

	cover = nil
	travelSpot = nil
	vaultPlan = nil
	target = nil
	moveVel = Vector3.zero
	setState("Default")
	CameraController.setYaw(yawOf(r.CFrame.LookVector))

	h.Died:Connect(function()
		cover = nil
		setState("Default")
	end)
end

function Locomotion.start()
	-- Os controles padrão do Roblox são desligados: este módulo lê a entrada
	-- e chama Humanoid:Move diretamente.
	-- O PlayerModule pode não existir ou chegar depois; não esperamos por ele.
	local function disableDefaultControls(instance: Instance)
		if instance.Name ~= "PlayerModule" or not instance:IsA("ModuleScript") then
			return
		end
		task.spawn(function()
			local ok, playerModule = pcall(require, instance)
			if ok and playerModule then
				pcall(function()
					(playerModule :: any):GetControls():Disable()
				end)
			end
		end)
	end
	local playerScripts = player:WaitForChild("PlayerScripts")
	local existing = playerScripts:FindFirstChild("PlayerModule")
	if existing then
		disableDefaultControls(existing)
	end
	playerScripts.ChildAdded:Connect(disableDefaultControls)

	local remotes = ReplicatedStorage:WaitForChild(MovementConfig.RemotesFolder)
	stateRemote = remotes:WaitForChild(MovementConfig.StateRemote) :: RemoteEvent

	Input.onPressed("Cover", onCoverPressed)
	Input.onReleased("Cover", onCoverReleased)
	Input.onPressed("Roll", tryRoll)
	Input.onPressed("SwapShoulder", CameraController.swapShoulder)

	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	RunService:BindToRenderStep("TheUnionLocomotion", Enum.RenderPriority.Camera.Value + 1, step)
end

return Locomotion
