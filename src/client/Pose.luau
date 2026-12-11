--!strict
-- Poses procedurais (sem assets de animação): agachar na cobertura baixa, espiar pelas
-- quinas, correr curvado até a cobertura e o rolamento. Funciona em R15 e, de forma
-- simplificada, em R6.
--
-- Roda em todos os clientes para todos os personagens. O jogador local usa o estado
-- local (sem latência); os outros usam os atributos que o servidor grava no Character.
-- A pose é aplicada por cima das animações do Animate, escrevendo o Transform das juntas
-- (Motor6D ou AnimationConstraint, via RigJoints)
-- no RunService.Stepped, que roda depois do Animator.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local RigJoints = require(script.Parent:WaitForChild("RigJoints"))

local Attr = MovementConfig.Attributes
local PoseCfg = MovementConfig.Pose

export type PoseState = {
	pose: string,
	low: boolean,
	aim: boolean,
	lean: number,
	rollStart: number?,
	vaultStart: number?,
	vaultHeight: number?,
}

type MotorSlot = {
	joint: RigJoints.Joint,
	base: CFrame,
	written: CFrame?,
}

type Rig = {
	character: Model,
	root: MotorSlot?,
	leftHip: MotorSlot?,
	rightHip: MotorSlot?,
	leftKnee: MotorSlot?,
	rightKnee: MotorSlot?,
	waist: MotorSlot?,
	neck: MotorSlot?,
	crouch: number,
	coverHunch: number,
	torsoPitch: number, -- inclinação total do tronco (raiz + cintura), lida pelo WeaponPose
	vaultReach: number, -- 0..1: braços esticados para o topo do obstáculo (WeaponPose)
	lean: number,
	hunch: number,
}

local Pose = {}

local localPlayer = Players.LocalPlayer
local localState: PoseState = { pose = "Default", low = false, aim = false, lean = 0 }
local rigs: { [Model]: Rig } = {}

-- Motor6D ou AnimationConstraint (o R15 novo usa AnimationConstraint).
local function findMotor(character: Model, names: { string }): MotorSlot?
	local joint = RigJoints.find(character, names)
	return if joint then { joint = joint, base = CFrame.identity, written = nil } else nil
end

local function getRig(character: Model): Rig
	local rig = rigs[character]
	if rig and rig.root and rig.root.joint.instance.Parent then
		return rig
	end
	local newRig: Rig = {
		character = character,
		root = findMotor(character, { "Root", "RootJoint" }),
		leftHip = findMotor(character, { "LeftHip", "Left Hip" }),
		rightHip = findMotor(character, { "RightHip", "Right Hip" }),
		leftKnee = findMotor(character, { "LeftKnee" }),
		rightKnee = findMotor(character, { "RightKnee" }),
		waist = findMotor(character, { "Waist" }),
		neck = findMotor(character, { "Neck" }),
		crouch = 0,
		coverHunch = 0,
		torsoPitch = 0,
		vaultReach = 0,
		lean = 0,
		hunch = 0,
	}
	rigs[character] = newRig
	return newRig
end

-- Aplica `offset` (no espaço do Part0, girando em torno da junta) por cima da
-- animação atual da junta.
local function apply(slot: MotorSlot?, offset: CFrame)
	if not slot then
		return
	end
	local joint = slot.joint
	local current = RigJoints.getTransform(joint)
	-- Se o Animator não reescreveu a junta neste frame, a base continua a anterior;
	-- assim o deslocamento não se acumula. (Comparação com folga: a AnimationConstraint
	-- pode devolver o valor com arredondamento.)
	local written = slot.written
	if written == nil or not current:FuzzyEq(written, 1e-4) then
		slot.base = current
	end
	local result = RigJoints.toJointSpace(joint, offset) * slot.base
	RigJoints.setTransform(joint, result)
	slot.written = result
end

local function stateFromAttributes(character: Model): PoseState
	local pose = character:GetAttribute(Attr.Pose)
	local lean = character:GetAttribute(Attr.Lean)
	local rollStart = character:GetAttribute(Attr.RollStart)
	local vaultStart = character:GetAttribute(Attr.VaultStart)
	local vaultHeight = character:GetAttribute(Attr.VaultHeight)
	return {
		pose = if typeof(pose) == "string" then pose else "Default",
		low = character:GetAttribute(Attr.Low) == true,
		aim = character:GetAttribute(Attr.Aim) == true,
		lean = if typeof(lean) == "number" then lean else 0,
		rollStart = if typeof(rollStart) == "number" then rollStart else nil,
		vaultStart = if typeof(vaultStart) == "number" then vaultStart else nil,
		vaultHeight = if typeof(vaultHeight) == "number" then vaultHeight else nil,
	}
end

local function smooth(current: number, target: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-PoseCfg.Smoothing * dt))
end

local function easeInOut(t: number): number
	return t * t * (3 - 2 * t)
end

local function updateRig(rig: Rig, state: PoseState, dt: number, now: number)
	local inCover = state.pose == "Cover"
	local targetCrouch = if inCover and state.low
		then (if state.aim then PoseCfg.AimCrouch else 1)
		else 0
	local targetCoverHunch = if inCover and state.low and not state.aim then 1 else 0
	local targetLean = if inCover and state.aim then state.lean else 0
	local targetHunch = if state.pose == "Travel" then 1 else 0

	rig.crouch = smooth(rig.crouch, targetCrouch, dt)
	rig.coverHunch = smooth(rig.coverHunch, targetCoverHunch, dt)
	rig.lean = smooth(rig.lean, targetLean, dt)
	rig.hunch = smooth(rig.hunch, targetHunch, dt)

	-- Rolamento em mergulho: 1) salta baixo com o corpo indo para a horizontal e as
	-- pernas esticadas, 2) cai rolando encolhido, 3) levanta ainda um pouco agachado.
	local rollAngle = 0
	local tuck = 0
	local lift = 0
	local legsBack = 0
	local rise = 0
	if state.pose == "Roll" and state.rollStart then
		local roll = MovementConfig.Roll
		local phase = math.clamp((now - state.rollStart) / roll.Duration, 0, 1)
		if phase < roll.DiveEnd then
			local q = phase / roll.DiveEnd
			rollAngle = -(math.pi / 2) * math.sin(q * math.pi / 2)
			lift = math.sin(math.pi * q) * roll.DiveLift
			legsBack = math.sin(math.pi * q)
		elseif phase < roll.RollEnd then
			local q = (phase - roll.DiveEnd) / (roll.RollEnd - roll.DiveEnd)
			rollAngle = -(math.pi / 2) - (3 * math.pi / 2) * easeInOut(q)
			tuck = math.sin(math.pi * math.min(q * 1.15, 1))
		else
			local q = (phase - roll.RollEnd) / (1 - roll.RollEnd)
			rollAngle = -2 * math.pi
			rise = 1 - easeInOut(q) -- termina agachado e vai ficando de pé
		end
	end

	-- Transpor. Mureta baixa: tronco à frente, mão no topo, pernas encolhidas passando de
	-- lado e aterrissagem agachada. Obstáculo alto: braços no topo, pernas empurrando a
	-- parede, corpo curvado passando por cima e queda amortecida do outro lado.
	local vaultPitch, vaultRoll, vaultHip, vaultKnee, vaultCrouch, reach = 0, 0, 0, 0, 0, 0
	if state.pose == "Vault" and state.vaultStart then
		local height = state.vaultHeight or 3
		local cover = MovementConfig.Cover
		local mantle = height > cover.MantleHeight
		local duration = if mantle then cover.MantleDuration else cover.VaultDuration
		local p = math.clamp((now - state.vaultStart) / duration, 0, 1)
		if mantle then
			if p < 0.42 then
				local q = p / 0.42
				reach = math.min(1, q * 3)
				vaultPitch = -math.rad(12) * q
				vaultHip = math.rad(65) * math.sin(math.pi * q)
				vaultKnee = -math.rad(85) * math.sin(math.pi * q)
			elseif p < 0.78 then
				local q = (p - 0.42) / 0.36
				reach = 1 - 0.6 * q
				vaultPitch = -math.rad(12) - math.rad(38) * math.sin(math.pi * q)
				vaultHip = math.rad(100) * math.sin(math.pi * math.min(q + 0.25, 1))
				vaultKnee = -math.rad(125) * math.sin(math.pi * math.min(q + 0.25, 1))
			else
				local q = (p - 0.78) / 0.22
				reach = 0.4 * (1 - q)
				vaultPitch = -math.rad(12) * (1 - q)
				vaultCrouch = 0.65 * math.sin(math.pi * q)
			end
		else
			if p < 0.3 then
				local q = p / 0.3
				reach = 0.8 * q
				vaultPitch = -math.rad(25) * q
				vaultCrouch = 0.3 * q
			elseif p < 0.65 then
				local q = (p - 0.3) / 0.35
				reach = 0.8 * (1 - q)
				vaultPitch = -math.rad(25)
				vaultRoll = math.rad(22) * math.sin(math.pi * q)
				vaultHip = math.rad(85) * math.sin(math.pi * q)
				vaultKnee = -math.rad(110) * math.sin(math.pi * q)
				vaultCrouch = 0.3 * (1 - q)
			else
				local q = (p - 0.65) / 0.35
				vaultPitch = -math.rad(25) * (1 - q)
				vaultCrouch = 0.5 * math.sin(math.pi * q)
			end
		end
	end
	rig.vaultReach = reach

	local hasKnees = rig.leftKnee ~= nil
	local crouchDrop = if hasKnees then PoseCfg.CrouchDrop else PoseCfg.CrouchDrop * 0.4
	local drop = (rig.crouch + vaultCrouch) * crouchDrop + tuck * 1.1 + rise * 0.6 - lift
	local pitch = -rig.hunch * PoseCfg.TravelHunch - rig.crouch * math.rad(10) + rollAngle + vaultPitch

	apply(
		rig.root,
		CFrame.new(rig.lean * PoseCfg.LeanOffset, -drop, 0)
			* CFrame.Angles(pitch, 0, -rig.lean * PoseCfg.LeanTilt + vaultRoll)
	)

	-- Tronco curvado sobre a cobertura baixa (só R15: cintura e pescoço)
	local waistPitch = -rig.coverHunch * PoseCfg.CrouchHunch
	if rig.waist then
		apply(rig.waist, CFrame.Angles(waistPitch, 0, 0))
		apply(rig.neck, CFrame.Angles(rig.coverHunch * PoseCfg.CrouchHeadUp, 0, 0))
	else
		waistPitch = 0
	end
	rig.torsoPitch = pitch + waistPitch

	if hasKnees then
		local hip = (rig.crouch + vaultCrouch) * PoseCfg.HipBend + tuck * math.rad(80) + rise * math.rad(45)
			- legsBack * math.rad(25) + vaultHip
		local knee = (rig.crouch + vaultCrouch) * PoseCfg.KneeBend - tuck * math.rad(110) - rise * math.rad(70) + vaultKnee
		apply(rig.leftHip, CFrame.Angles(hip, 0, 0))
		apply(rig.rightHip, CFrame.Angles(hip, 0, 0))
		apply(rig.leftKnee, CFrame.Angles(knee, 0, 0))
		apply(rig.rightKnee, CFrame.Angles(knee, 0, 0))
	end
end

-- Inclinação do tronco do personagem (radianos, negativo = para a frente), para os
-- braços da arma compensarem e continuarem apontando para a mira.
function Pose.getTorsoPitch(character: Model): number
	local rig = rigs[character]
	return if rig then rig.torsoPitch else 0
end

-- 0..1: quanto os braços devem se esticar para o topo do obstáculo ao transpor.
function Pose.getVaultReach(character: Model): number
	local rig = rigs[character]
	return if rig then rig.vaultReach else 0
end

function Pose.setLocal(state: PoseState)
	localState = state
end

function Pose.start()
	RunService.Stepped:Connect(function(_, dt)
		local now = workspace:GetServerTimeNow()
		local alive: { [Model]: boolean } = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character and character.Parent then
				alive[character] = true
				local state = if player == localPlayer then localState else stateFromAttributes(character)
				updateRig(getRig(character), state, dt, now)
			end
		end
		for character in rigs do
			if not alive[character] then
				rigs[character] = nil
			end
		end
	end)
end

return Pose
