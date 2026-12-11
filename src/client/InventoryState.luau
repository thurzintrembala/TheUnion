--!strict
-- Lado cliente do inventário: lê o JSON que o servidor publica no atributo do Player,
-- avisa quem quiser saber das mudanças e envia pedidos de equipar/desequipar.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))

type Item = Items.Item

export type State = {
	items: { [string]: string }, -- uid -> id
	equipped: { [string]: string }, -- slot -> uid
}

local InventoryState = {}

local player = Players.LocalPlayer
local state: State = { items = {}, equipped = {} }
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
	state = {
		items = (decoded :: any).items or {},
		equipped = (decoded :: any).equipped or {},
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

function InventoryState.start()
	local folder = ReplicatedStorage:WaitForChild(InventoryConfig.RemotesFolder)
	remote = folder:WaitForChild(InventoryConfig.ActionRemote) :: RemoteEvent
	player:GetAttributeChangedSignal(InventoryConfig.StateAttribute):Connect(read)
	read()
end

return InventoryState
