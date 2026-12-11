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
	crouch: number,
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
		crouch = 0,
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
	return {
		pose = if typeof(pose) == "string" then pose else "Default",
		low = character:GetAttribute(Attr.Low) == true,
		aim = character:GetAttribute(Attr.Aim) == true,
		lean = if typeof(lean) == "number" then lean else 0,
		rollStart = if typeof(rollStart) == "number" then rollStart else nil,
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
	local targetCrouch = if inCover and state.low and not state.aim
		then 1
		elseif state.pose == "Vault" then 0.6
		else 0
	local targetLean = if inCover and state.aim then state.lean else 0
	local targetHunch = if state.pose == "Travel" then 1 else 0

	rig.crouch = smooth(rig.crouch, targetCrouch, dt)
	rig.lean = smooth(rig.lean, targetLean, dt)
	rig.hunch = smooth(rig.hunch, targetHunch, dt)

	local rollAngle = 0
	local tuck = 0
	if state.pose == "Roll" and state.rollStart then
		local phase = math.clamp((now - state.rollStart) / MovementConfig.Roll.Duration, 0, 1)
		rollAngle = -2 * math.pi * easeInOut(phase)
		tuck = math.sin(math.pi * phase)
	end

	local hasKnees = rig.leftKnee ~= nil
	local crouchDrop = if hasKnees then PoseCfg.CrouchDrop else PoseCfg.CrouchDrop * 0.4
	local drop = rig.crouch * crouchDrop + tuck * 1.1
	local pitch = -rig.hunch * PoseCfg.TravelHunch - rig.crouch * math.rad(10) + rollAngle

	apply(
		rig.root,
		CFrame.new(rig.lean * PoseCfg.LeanOffset, -drop, 0)
			* CFrame.Angles(pitch, 0, -rig.lean * PoseCfg.LeanTilt)
	)

	if hasKnees then
		local hip = rig.crouch * PoseCfg.HipBend + tuck * math.rad(80)
		local knee = rig.crouch * PoseCfg.KneeBend - tuck * math.rad(110)
		apply(rig.leftHip, CFrame.Angles(hip, 0, 0))
		apply(rig.rightHip, CFrame.Angles(hip, 0, 0))
		apply(rig.leftKnee, CFrame.Angles(knee, 0, 0))
		apply(rig.rightKnee, CFrame.Angles(knee, 0, 0))
	end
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
