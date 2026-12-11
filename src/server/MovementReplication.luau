--!strict
-- Recebe o estado de movimento de cada cliente (pose, cobertura, mira, espiar, rolamento),
-- valida e grava como atributos no Character. Os clientes leem esses atributos para
-- desenhar a pose procedural dos outros jogadores.
--
-- A física do personagem é do próprio cliente (network ownership padrão do Roblox).
-- Aqui só validamos formato, frequência e o cooldown do rolamento.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))

local Attr = MovementConfig.Attributes

local VALID_POSES = {
	Default = true,
	Travel = true,
	Cover = true,
	Roll = true,
	Vault = true,
}

local MAX_MESSAGES_PER_SECOND = 30

local MovementReplication = {}

type Budget = { windowStart: number, count: number, lastRoll: number }

local budgets: { [Player]: Budget } = {}

local function allow(player: Player): boolean
	local now = os.clock()
	local budget = budgets[player]
	if not budget then
		budget = { windowStart = now, count = 0, lastRoll = -math.huge }
		budgets[player] = budget
	end
	if now - budget.windowStart >= 1 then
		budget.windowStart = now
		budget.count = 0
	end
	budget.count += 1
	return budget.count <= MAX_MESSAGES_PER_SECOND
end

local function onState(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	if not allow(player) then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local data = payload :: { [string]: unknown }

	local pose = data.pose
	if typeof(pose) ~= "string" or not VALID_POSES[pose] then
		return
	end

	local low = data.low == true
	local aim = data.aim == true
	local lean = 0
	if typeof(data.lean) == "number" then
		local value = data.lean :: number
		lean = if value > 0 then 1 elseif value < 0 then -1 else 0
	end

	if pose == "Roll" and character:GetAttribute(Attr.Pose) ~= "Roll" then
		local budget = budgets[player]
		local now = os.clock()
		-- Pequena folga para latência
		if now - budget.lastRoll < MovementConfig.Roll.Cooldown * 0.8 then
			return
		end
		budget.lastRoll = now

		character:SetAttribute(Attr.RollStart, workspace:GetServerTimeNow())
	end

	if pose == "Vault" then
		local height = if typeof(data.vaultHeight) == "number" then data.vaultHeight :: number else 0
		if height ~= height then
			height = 0 -- NaN
		end
		character:SetAttribute(Attr.VaultHeight, math.clamp(height, 0, MovementConfig.Cover.VaultMaxHeight))
		if character:GetAttribute(Attr.Pose) ~= "Vault" then
			character:SetAttribute(Attr.VaultStart, workspace:GetServerTimeNow())
		end
	end

	character:SetAttribute(Attr.Pose, pose)
	character:SetAttribute(Attr.Low, low)
	character:SetAttribute(Attr.Aim, aim)
	character:SetAttribute(Attr.Lean, lean)
end

function MovementReplication.start()
	-- Corpo transpondo um obstáculo não colide com o cenário
	local group = MovementConfig.VaultCollisionGroup
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
	PhysicsService:CollisionGroupSetCollidable(group, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(group, group, false)

	local folder = Instance.new("Folder")
	folder.Name = MovementConfig.RemotesFolder

	local stateRemote = Instance.new("RemoteEvent")
	stateRemote.Name = MovementConfig.StateRemote
	stateRemote.Parent = folder

	folder.Parent = ReplicatedStorage

	stateRemote.OnServerEvent:Connect(onState)

	Players.PlayerRemoving:Connect(function(player)
		budgets[player] = nil
	end)
end

return MovementReplication
