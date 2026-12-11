--!strict
-- Soma os atributos das peças equipadas (StatsConfig.Base + Items[...].stats), publica o
-- total em atributos do Player (TU_Stat_*) e aplica vida/escudo máximos ao personagem.
-- O combate lê crítico e dano daqui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local StatsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StatsConfig"))
local Damageable = require(script.Parent:WaitForChild("Damageable"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

local PlayerStats = {}

local totals: { [Player]: { [string]: number } } = {}

local function compute(player: Player): { [string]: number }
	local result: { [string]: number } = table.clone(StatsConfig.Base)
	for _, item in Inventory.getAllEquipped(player) do
		if item.kind == "Gear" and item.stats then
			for key, value in item.stats do
				result[key] = (result[key] or 0) + value
			end
		end
	end
	result.CritChance = math.min(result.CritChance or 0, StatsConfig.MaxCritChance)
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
