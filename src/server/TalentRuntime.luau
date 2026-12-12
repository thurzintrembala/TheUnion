--!strict
-- Parte dinâmica dos efeitos das armas (Shared/Talents.luau): roda os hooks no servidor,
-- guarda o estado de cada efeito por jogador e os buffs temporários de stats.
--
-- O combate chama `emit` nos eventos (disparo, acerto, abate, recarga, troca de arma) e
-- `damageMultiplier` em cada projétil. Os buffs ativos somam nos stats do combate
-- (`getBuffs`) e vão para o cliente no atributo `TU_Buffs` (JSON key -> valor), para
-- cadência, precisão, recarga e estabilidade também valerem do lado do cliente.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Talents = require(Shared:WaitForChild("Talents"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

type Talent = Talents.Talent
type Context = Talents.Context

type Buff = { key: string, value: number, expires: number }

local TalentRuntime = {}

local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))

local WEAPON_SLOTS = { "Primary1", "Primary2", "Secondary" }

local states: { [Player]: { [string]: { [string]: any } } } = {}
local buffs: { [Player]: { [string]: Buff } } = {}
local nextBuffId = 0

local function publishBuffs(player: Player)
	local totals: { [string]: number } = {}
	for _, buff in buffs[player] or {} do
		totals[buff.key] = (totals[buff.key] or 0) + buff.value
	end
	player:SetAttribute(CombatConfig.BuffsAttribute, if next(totals) then HttpService:JSONEncode(totals) else nil)
end

local function addBuff(player: Player, key: string, value: number, duration: number, tag: string?)
	local list = buffs[player]
	if not list then
		list = {}
		buffs[player] = list
	end
	local id = tag
	if not id then
		nextBuffId += 1
		id = "#" .. nextBuffId
	end
	list[id :: string] = { key = key, value = value, expires = os.clock() + duration }
	publishBuffs(player)
end

-- Soma dos buffs ativos do jogador (stat -> valor).
function TalentRuntime.getBuffs(player: Player): { [string]: number }
	local totals: { [string]: number } = {}
	local now = os.clock()
	for _, buff in buffs[player] or {} do
		if buff.expires > now then
			totals[buff.key] = (totals[buff.key] or 0) + buff.value
		end
	end
	return totals
end

local function contextFor(player: Player, slot: string, active: boolean, talent: Talent): Context?
	local item, roll = Inventory.getEquippedEntry(player, slot)
	if not item or not roll then
		return nil
	end
	local weapon = if item.kind == "Weapon" then WeaponRolls.resolve(item, roll) else nil
	local perPlayer = states[player]
	if not perPlayer then
		perPlayer = {}
		states[player] = perPlayer
	end
	local state = perPlayer[talent.id]
	if not state then
		state = {}
		perPlayer[talent.id] = state
	end
	return {
		player = player,
		slot = slot,
		active = active,
		weapon = weapon,
		roll = roll,
		state = state,
		now = os.clock(),
		addBuff = function(key: string, value: number, duration: number, tag: string?)
			addBuff(player, key, value, duration, if tag then talent.id .. ":" .. tag else nil)
		end,
	}
end

-- Efeitos que valem agora: o da arma na mão, os `whileHolstered` das outras equipadas e
-- os de todos os equipamentos vestidos.
local function activeTalents(player: Player, activeSlot: string?): { { talent: Talent, slot: string, active: boolean } }
	local result = {}
	for _, slot in InventoryConfig.GearSlots do
		local _, roll = Inventory.getEquippedEntry(player, slot)
		local talent = if roll then Talents.get(roll.effect) else nil
		if talent and talent.hooks then
			table.insert(result, { talent = talent, slot = slot, active = true })
		end
	end
	for _, slot in WEAPON_SLOTS do
		local _, roll = Inventory.getEquippedWeapon(player, slot)
		local talent = if roll then Talents.get(roll.effect) else nil
		if talent and talent.hooks then
			local active = slot == activeSlot
			if active or talent.whileHolstered then
				table.insert(result, { talent = talent, slot = slot, active = active })
			end
		end
	end
	return result
end

-- Chama o hook `event` dos efeitos que valem agora.
function TalentRuntime.emit(player: Player, activeSlot: string?, event: string, ...: any)
	for _, entry in activeTalents(player, activeSlot) do
		local hook = (entry.talent.hooks :: any)[event]
		if hook then
			local ctx = contextFor(player, entry.slot, entry.active, entry.talent)
			if ctx then
				local ok, err = pcall(hook, ctx, ...)
				if not ok then
					warn(string.format("[Talents] %s.%s: %s", entry.talent.id, event, tostring(err)))
				end
			end
		end
	end
end

-- Hook de um único slot (entrar/sair da mão).
function TalentRuntime.emitSlot(player: Player, slot: string, active: boolean, event: string)
	local _, roll = Inventory.getEquippedWeapon(player, slot)
	local talent = if roll then Talents.get(roll.effect) else nil
	local hook = if talent and talent.hooks then (talent.hooks :: any)[event] else nil
	if talent and hook then
		local ctx = contextFor(player, slot, active, talent)
		if ctx then
			local ok, err = pcall(hook, ctx)
			if not ok then
				warn(string.format("[Talents] %s.%s: %s", talent.id, event, tostring(err)))
			end
		end
	end
end

-- Produto dos multiplicadores de dano dos efeitos para um projétil.
function TalentRuntime.damageMultiplier(player: Player, activeSlot: string?, hit: Talents.HitInfo): number
	local multiplier = 1
	for _, entry in activeTalents(player, activeSlot) do
		local hooks = entry.talent.hooks :: Talents.Hooks
		local modify = hooks.modifyDamage
		if modify then
			local ctx = contextFor(player, entry.slot, entry.active, entry.talent)
			if ctx then
				local ok, result = pcall(modify, ctx, hit)
				if ok and typeof(result) == "number" then
					multiplier *= result
				elseif not ok then
					warn(string.format("[Talents] %s.modifyDamage: %s", entry.talent.id, tostring(result)))
				end
			end
		end
	end
	return multiplier
end

local function reset(player: Player)
	states[player] = nil
	buffs[player] = nil
	publishBuffs(player)
end

function TalentRuntime.start()
	-- Tira buffs vencidos (e avisa o cliente)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for player, list in buffs do
			local changed = false
			for id, buff in list do
				if buff.expires <= now then
					list[id] = nil
					changed = true
				end
			end
			if changed then
				publishBuffs(player)
			end
		end
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			reset(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		buffs[player] = nil
	end)
end

return TalentRuntime
