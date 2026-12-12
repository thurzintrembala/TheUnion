--!strict
-- Soma os atributos das peças equipadas (StatsConfig.Base + Items[...].stats), publica o
-- total em atributos do Player (TU_Stat_*) e aplica vida/escudo máximos ao personagem.
-- O combate lê crítico e dano daqui.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GearRolls = require(Shared:WaitForChild("GearRolls"))
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local Damageable = require(script.Parent:WaitForChild("Damageable"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

local PlayerStats = {}

local totals: { [Player]: { [string]: number } } = {}

local function compute(player: Player): { [string]: number }
	local result: { [string]: number } = table.clone(StatsConfig.Base)
	for _, slot in InventoryConfig.GearSlots do
		local item, roll = Inventory.getEquippedEntry(player, slot)
		if item and item.kind == "Gear" then
			for key, value in GearRolls.resolve(item, roll) do
				result[key] = (result[key] or 0) + value
			end
		end
	end
	for key, limit in StatsConfig.Max do
		result[key] = math.min(result[key] or 0, limit)
	end
	return result
end

local function applyToCharacter(player: Player)
	local character = player.Character
	local stats = totals[player]
	if character and stats then
		Damageable.setMax(character, stats.Health, stats.Shield)
	end
end

local function refresh(player: Player)
	local stats = compute(player)
	totals[player] = stats
	for key, value in stats do
		player:SetAttribute(StatsConfig.AttributePrefix .. key, value)
	end
	applyToCharacter(player)
end

function PlayerStats.get(player: Player): { [string]: number }
	return totals[player] or StatsConfig.Base
end

-- Regeneração de vida e escudo por segundo, depois de `RegenDelay` sem levar dano.
local REGEN_TICK = 0.2
local regenElapsed = 0
local function regen(dt: number)
	regenElapsed += dt
	if regenElapsed < REGEN_TICK then
		return
	end
	local step = regenElapsed
	regenElapsed = 0
	local now = os.clock()
	for player, stats in totals do
		local healthRegen = stats.HealthRegen or 0
		local shieldRegen = stats.ShieldRegen or 0
		local character = player.Character
		if character and (healthRegen > 0 or shieldRegen > 0) and Damageable.isAlive(character) then
			local lastDamaged = character:GetAttribute("TU_LastDamaged")
			if typeof(lastDamaged) ~= "number" or now - lastDamaged >= StatsConfig.RegenDelay then
				local humanoid = Damageable.getHumanoid(character) :: Humanoid
				if healthRegen > 0 and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.Health + healthRegen * step, humanoid.MaxHealth)
				end
				local shield, maxShield = Damageable.getShield(character)
				if shieldRegen > 0 and shield < maxShield then
					character:SetAttribute(StatsConfig.ShieldAttribute, math.min(shield + shieldRegen * step, maxShield))
				end
			end
		end
	end
end

function PlayerStats.start()
	-- Sem regeneração automática de vida do Roblox: um Script vazio chamado "Health" em
	-- StarterCharacterScripts substitui o padrão.
	local characterScripts = StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts")
	if characterScripts and not characterScripts:FindFirstChild("Health") then
		local blank = Instance.new("Script")
		blank.Name = "Health"
		blank.Parent = characterScripts
	end

	Inventory.onChanged(refresh)
	RunService.Heartbeat:Connect(regen)

	local function watch(player: Player)
		refresh(player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if not humanoid then
				return
			end
			-- Personagem novo nasce cheio.
			character:SetAttribute(StatsConfig.ShieldAttribute, nil)
			character:SetAttribute(StatsConfig.MaxShieldAttribute, nil)
			applyToCharacter(player)
			Damageable.restore(character)
		end)
		if player.Character then
			applyToCharacter(player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		totals[player] = nil
	end)
end

return PlayerStats
