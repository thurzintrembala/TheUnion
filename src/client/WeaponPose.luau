--!strict
-- Pose dos braços segurando a arma (procedural, sem assets de animação).
--   Sem mirar: arma baixa à frente do peito ("pronto baixo").
--   Mirando ou atirando: braços na altura dos olhos; o jogador local acompanha a
--   inclinação da câmera.
-- Substitui a animação dos ombros, cotovelos e pulsos sempre que o personagem tem uma
-- arma na mão (atributo TU_WeaponClass). Roda para todos os personagens, como Pose.luau,
-- e funciona com juntas Motor6D ou AnimationConstraint (RigJoints).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local Pose = require(script.Parent:WaitForChild("Pose"))
local RigJoints = require(script.Parent:WaitForChild("RigJoints"))

type Joint = RigJoints.Joint

type Arms = {
	rightShoulder: Joint?,
	rightElbow: Joint?,
	rightWrist: Joint?,
	leftShoulder: Joint?,
	leftElbow: Joint?,
	leftWrist: Joint?,
	raise: number, -- 0 = baixa, 1 = mirando
	pitch: number,
}

local WeaponPose = {}

local localPlayer = Players.LocalPlayer
local rigs: { [Model]: Arms } = {}
local localRaised = false

local LOW_PITCH = math.rad(-14)

-- Ângulos da pose (graus). O braço direito vira para dentro para trazer a arma para a
-- frente do peito e o pulso compensa, deixando o cano reto para a frente. O braço sobe um
-- pouco a mais que a mira e o pulso desce o mesmo tanto, para a arma ficar mais alta.
local RIGHT_YAW = 30
local WRIST_YAW = 33
local RAISE_EXTRA = 12
local LEFT_YAW = -62
local LEFT_ELBOW = 14
local REACH_UP = 150 -- braços ao transpor (graus acima da posição de descanso)


local function getArms(character: Model): Arms
	local arms = rigs[character]
	if arms and RigJoints.isValid(arms.rightShoulder) then
		return arms
	end
	-- Motor6D ou AnimationConstraint (R15 novo)
	local created: Arms = {
		rightShoulder = RigJoints.find(character, { "RightShoulder" }),
		rightElbow = RigJoints.find(character, { "RightElbow" }),
		rightWrist = RigJoints.find(character, { "RightWrist" }),
		leftShoulder = RigJoints.find(character, { "LeftShoulder" }),
		leftElbow = RigJoints.find(character, { "LeftElbow" }),
		leftWrist = RigJoints.find(character, { "LeftWrist" }),
		raise = 0,
		pitch = LOW_PITCH,
	}
	rigs[character] = created
	return created
end

-- Substitui a animação da junta pela pose (giro no espaço da parte).
local function set(joint: Joint?, pose: CFrame)
	if joint then
		RigJoints.setTransform(joint, RigJoints.toJointSpace(joint, pose))
	end
end

local function update(arms: Arms, raised: boolean, targetPitch: number, torsoPitch: number, reach: number, dt: number)
	local a = 1 - math.exp(-16 * dt)
	arms.raise += ((if raised then 1 else 0) - arms.raise) * a
	local wanted = if raised then targetPitch else LOW_PITCH
	arms.pitch += (wanted - arms.pitch) * a

	local pitch = math.clamp(arms.pitch, math.rad(-70), math.rad(70))
	-- Com o tronco inclinado (agachado, curvado), os braços compensam para a arma
	-- continuar na mira; com a arma baixa, a compensação é parcial.
	local up = math.rad(90 + RAISE_EXTRA) + pitch - torsoPitch * (0.4 + 0.6 * arms.raise)
	-- Transpondo: os dois braços esticam para a frente e para cima (mãos no topo)
	local reachUp = math.rad(REACH_UP)
	local upRight = up + (reachUp - up) * reach
	local upLeft = (up - math.rad(4)) + (reachUp - (up - math.rad(4))) * reach
	local rightYaw = math.rad(RIGHT_YAW) * (1 - reach)
	local leftYaw = math.rad(LEFT_YAW) * (1 - reach)
	set(arms.rightShoulder, CFrame.Angles(0, rightYaw, 0) * CFrame.Angles(upRight, 0, 0))
	set(arms.rightElbow, CFrame.identity)
	set(arms.rightWrist, CFrame.Angles(0, 0, math.rad(WRIST_YAW)) * CFrame.Angles(math.rad(-RAISE_EXTRA), 0, 0))
	set(arms.leftShoulder, CFrame.Angles(0, leftYaw, 0) * CFrame.Angles(upLeft, 0, 0))
	set(arms.leftElbow, CFrame.Angles(math.rad(LEFT_ELBOW), 0, 0))
	set(arms.leftWrist, CFrame.identity)
end

-- O jogador local avisa se está com a arma levantada (mirando ou atirando).
function WeaponPose.setLocalRaised(value: boolean)
	localRaised = value
end

function WeaponPose.start()
	RunService.Stepped:Connect(function(_, dt)
		local alive: { [Model]: boolean } = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character and character.Parent and character:GetAttribute(CombatConfig.ActiveClassAttribute) then
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					alive[character] = true
					local arms = getArms(character)
					local torsoPitch = Pose.getTorsoPitch(character)
					local reach = Pose.getVaultReach(character)
					if player == localPlayer then
						update(arms, localRaised, CameraController.getPitch(), torsoPitch, reach, dt)
					else
						local aiming = character:GetAttribute(MovementConfig.Attributes.Aim) == true
						update(arms, aiming, 0, torsoPitch, reach, dt)
					end
				end
			end
		end
		for character in rigs do
			if not alive[character] then
				rigs[character] = nil
			end
		end
	end)
end

return WeaponPose
