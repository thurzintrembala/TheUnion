--!strict
-- Lado cliente do inventário: lê o JSON que o servidor publica no atributo do Player,
-- avisa quem quiser saber das mudanças e envia pedidos de equipar/desequipar.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))

type Item = Items.Item
type Roll = WeaponRolls.Roll

export type State = {
	items: { [string]: string }, -- uid -> id
	equipped: { [string]: string }, -- slot -> uid
	rolls: { [string]: Roll }, -- uid -> rolagem da arma
}

local InventoryState = {}

local player = Players.LocalPlayer
local state: State = { items = {}, equipped = {}, rolls = {} }
local listeners: { () -> () } = {}
local remote: RemoteEvent? = nil

local function read()
	local raw = player:GetAttribute(InventoryConfig.StateAttribute)
	if typeof(raw) ~= "string" then
		return
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or typeof(decoded) ~= "table" then
		return
	end
	local rolls: { [string]: Roll } = {}
	local rawRolls = (decoded :: any).rolls
	if typeof(rawRolls) == "table" then
		for uid, raw in rawRolls do
			-- Mantém a mesma tabela se a rolagem não mudou (o cache de WeaponRolls usa a
			-- tabela como chave).
			local previous = state.rolls[uid]
			local roll = WeaponRolls.sanitize(raw)
			if roll then
				rolls[uid] = if previous and HttpService:JSONEncode(previous) == HttpService:JSONEncode(roll)
					then previous
					else roll
			end
		end
	end
	state = {
		items = (decoded :: any).items or {},
		equipped = (decoded :: any).equipped or {},
		rolls = rolls,
	}
	for _, callback in listeners do
		task.spawn(callback)
	end
end

function InventoryState.get(): State
	return state
end

function InventoryState.getEquipped(slot: string): Item?
	local uid = state.equipped[slot]
	local id = if uid then state.items[uid] else nil
	return if id then Items.get(id) else nil
end

-- Rolagem de uma arma (raridade, dano, stats), ou nil.
function InventoryState.getRoll(uid: string): Roll?
	return state.rolls[uid]
end

-- Arma equipada num slot: modelo, rolagem e uid.
function InventoryState.getEquippedWeapon(slot: string): (Item?, Roll?, string?)
	local uid = state.equipped[slot]
	local id = if uid then state.items[uid] else nil
	local item = if id then Items.get(id) else nil
	if not item or item.kind ~= "Weapon" then
		return nil, nil, nil
	end
	return item, state.rolls[uid :: string], uid
end

function InventoryState.slotOf(uid: string): string?
	for slot, equippedUid in state.equipped do
		if equippedUid == uid then
			return slot
		end
	end
	return nil
end

-- Itens não equipados (uid -> item), a "mochila".
function InventoryState.getBackpack(): { [string]: Item }
	local result: { [string]: Item } = {}
	for uid, id in state.items do
		local item = Items.get(id)
		if item and not InventoryState.slotOf(uid) then
			result[uid] = item
		end
	end
	return result
end

function InventoryState.onChanged(callback: () -> ())
	table.insert(listeners, callback)
end

function InventoryState.equip(uid: string, slot: string?)
	if remote then
		remote:FireServer({ action = "equip", uid = uid, slot = slot })
	end
end

function InventoryState.unequip(slot: string)
	if remote then
		remote:FireServer({ action = "unequip", slot = slot })
	end
end

-- Menu temporário de testes: pede uma arma do modelo `id` com a raridade `rarity`.
function InventoryState.devGive(id: string, rarity: string)
	if remote then
		remote:FireServer({ action = "devGive", id = id, rarity = rarity })
	end
end

-- Menu temporário de testes: esvazia a mochila.
function InventoryState.devClear()
	if remote then
		remote:FireServer({ action = "devClear" })
	end
end

function InventoryState.start()
	local folder = ReplicatedStorage:WaitForChild(InventoryConfig.RemotesFolder)
	remote = folder:WaitForChild(InventoryConfig.ActionRemote) :: RemoteEvent
	player:GetAttributeChangedSignal(InventoryConfig.StateAttribute):Connect(read)
	read()
end

return InventoryState
