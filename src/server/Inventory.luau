--!strict
-- Inventário autoritativo no servidor. Cada jogador tem:
--   items     uid -> id do item (tudo o que possui, equipado ou não)
--   equipped  slot -> uid (7 peças vestíveis + 2 armas principais + 1 secundária)
-- Itens não equipados ficam na "mochila" (lista do menu).
--
-- O estado vai para o cliente como JSON no atributo do Player
-- (InventoryConfig.StateAttribute). O cliente pede trocas pelo RemoteEvent
-- InventoryAction; o servidor valida e publica de novo.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))

type Item = Items.Item

type PlayerInventory = {
	items: { [string]: string },
	equipped: { [string]: string },
	nextUid: number,
}

local Inventory = {}

local inventories: { [Player]: PlayerInventory } = {}
local listeners: { (Player) -> () } = {}
local lastAction: { [Player]: number } = {}

local VALID_SLOTS: { [string]: boolean } = {}
for _, slot in InventoryConfig.GearSlots do
	VALID_SLOTS[slot] = true
end
for _, slot in InventoryConfig.WeaponSlots do
	VALID_SLOTS[slot] = true
end

local function publish(player: Player)
	local inv = inventories[player]
	if not inv then
		return
	end
	player:SetAttribute(
		InventoryConfig.StateAttribute,
		HttpService:JSONEncode({ items = inv.items, equipped = inv.equipped })
	)
	for _, callback in listeners do
		task.spawn(callback, player)
	end
end

local function slotOf(inv: PlayerInventory, uid: string): string?
	for slot, equippedUid in inv.equipped do
		if equippedUid == uid then
			return slot
		end
	end
	return nil
end

local function backpackCount(inv: PlayerInventory): number
	local count = 0
	for uid in inv.items do
		if not slotOf(inv, uid) then
			count += 1
		end
	end
	return count
end

-- Chamado sempre que o inventário de alguém muda (equipar, desequipar, ganhar item).
function Inventory.onChanged(callback: (Player) -> ())
	table.insert(listeners, callback)
end

-- Item equipado em um slot, ou nil.
function Inventory.getEquipped(player: Player, slot: string): Item?
	local inv = inventories[player]
	if not inv then
		return nil
	end
	local uid = inv.equipped[slot]
	local id = if uid then inv.items[uid] else nil
	return if id then Items.get(id) else nil
end

-- Todos os itens equipados (slot -> item).
function Inventory.getAllEquipped(player: Player): { [string]: Item }
	local result: { [string]: Item } = {}
	local inv = inventories[player]
	if not inv then
		return result
	end
	for slot, uid in inv.equipped do
		local id = inv.items[uid]
		local item = if id then Items.get(id) else nil
		if item then
			result[slot] = item
		end
	end
	return result
end

function Inventory.give(player: Player, id: string): string?
	local inv = inventories[player]
	if not inv or not Items.get(id) then
		return nil
	end
	local uid = tostring(inv.nextUid)
	inv.nextUid += 1
	inv.items[uid] = id
	publish(player)
	return uid
end

-- Equipa o item `uid`. Sem slot, escolhe um: o do item, ou o primeiro slot de arma
-- principal livre. Se o slot estiver ocupado, o item que estava lá volta para a mochila
-- (ou troca de lugar, se o novo item já estava equipado em outro slot).
function Inventory.equip(player: Player, uid: string, slot: string?): boolean
	local inv = inventories[player]
	if not inv then
		return false
	end
	local id = inv.items[uid]
	local item = if id then Items.get(id) else nil
	if not item then
		return false
	end

	local target = slot
	if target == nil then
		if item.kind == "Gear" or item.slot == "Secondary" then
			target = item.slot
		elseif inv.equipped.Primary1 == nil then
			target = "Primary1"
		elseif inv.equipped.Primary2 == nil then
			target = "Primary2"
		else
			target = "Primary1"
		end
	end
	local targetSlot = target :: string
	if not VALID_SLOTS[targetSlot] or not Items.fits(item, targetSlot) then
		return false
	end

	local from = slotOf(inv, uid)
	if from == targetSlot then
		return true
	end
	local displaced = inv.equipped[targetSlot]
	if from then
		-- Troca de lugar (ex.: arma principal 1 <-> 2)
		inv.equipped[from] = displaced
	end
	inv.equipped[targetSlot] = uid
	publish(player)
	return true
end

function Inventory.unequip(player: Player, slot: string): boolean
	local inv = inventories[player]
	if not inv or not inv.equipped[slot] then
		return false
	end
	if backpackCount(inv) >= InventoryConfig.BackpackCapacity then
		return false
	end
	inv.equipped[slot] = nil
	publish(player)
	return true
end

local function onAction(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < 0.08 then
		return
	end
	lastAction[player] = now

	local data = payload :: { [string]: unknown }
	local action = data.action
	local slot = data.slot
	if slot ~= nil and (typeof(slot) ~= "string" or not VALID_SLOTS[slot :: string]) then
		return
	end
	if action == "equip" and typeof(data.uid) == "string" then
		Inventory.equip(player, data.uid :: string, slot :: string?)
	elseif action == "unequip" and typeof(slot) == "string" then
		Inventory.unequip(player, slot :: string)
	end
end

local function setup(player: Player)
	local inv: PlayerInventory = { items = {}, equipped = {}, nextUid = 1 }
	inventories[player] = inv
	for _, slot in InventoryConfig.GearSlots do
		local id = Items.StarterLoadout[slot]
		if id then
			local uid = tostring(inv.nextUid)
			inv.nextUid += 1
			inv.items[uid] = id
			inv.equipped[slot] = uid
		end
	end
	for _, slot in InventoryConfig.WeaponSlots do
		local id = Items.StarterLoadout[slot]
		if id then
			local uid = tostring(inv.nextUid)
			inv.nextUid += 1
			inv.items[uid] = id
			inv.equipped[slot] = uid
		end
	end
	publish(player)
end

function Inventory.start()
	local folder = Instance.new("Folder")
	folder.Name = InventoryConfig.RemotesFolder
	local remote = Instance.new("RemoteEvent")
	remote.Name = InventoryConfig.ActionRemote
	remote.Parent = folder
	folder.Parent = ReplicatedStorage
	remote.OnServerEvent:Connect(onAction)

	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		if not inventories[player] then
			setup(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		inventories[player] = nil
		lastAction[player] = nil
	end)
end

return Inventory
