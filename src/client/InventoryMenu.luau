--!strict
-- Menu de inventário (tecla I / Select no gamepad).
--   Esquerda: peças vestíveis equipadas (7 slots)
--   Centro:   armas equipadas (2 principais + 1 secundária)
--   Direita:  mochila (itens não equipados)
-- Clicar num slot equipado desequipa (vai para a mochila); clicar num item da mochila
-- equipa no slot dele. Com o menu aberto o cursor fica livre e a câmera para.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local Input = require(script.Parent:WaitForChild("Input"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Item = Items.Item

local InventoryMenu = {}

local gui: ScreenGui
local gearList: Frame
local weaponList: Frame
local backpackList: ScrollingFrame
local open = false
local externalOpen = false -- outro menu em tela cheia aberto (bancada)
local ROW_HEIGHT = 74
local ROW_GAP = 4
local openListeners: { (boolean) -> () } = {}

-- Texto extra por item (o sistema de stats preenche com os atributos). `uid` identifica
-- a cópia (armas têm rolagem própria).
local describe: (Item, string?) -> string = function(item)
	return item.description or ""
end

local function column(title: string, position: UDim2, size: UDim2, parent: Instance): Frame
	local holder = Ui.frame({
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Ui.label({
		Text = Ui.upper(title),
		Font = Ui.FontBold,
		TextSize = 15,
		TextColor3 = Ui.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 24),
		Parent = holder,
	})
	Ui.frame({
		BackgroundColor3 = Ui.Colors.Accent,
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.fromOffset(0, 26),
		Parent = holder,
	})
	return holder
end

local function itemRow(
	parent: Instance,
	order: number,
	caption: string,
	item: Item?,
	uid: string?,
	onClick: () -> ()
)
	-- Armas: cor e nome da raridade
	local roll = if uid then InventoryState.getRoll(uid) else nil
	local tier = if roll then Rarity.get(roll.rarity) else nil
	if tier then
		caption = caption .. "  ·  " .. tier.name
	end
	local button = Ui.button({
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		BackgroundColor3 = if item then Ui.Colors.PanelLight else Ui.Colors.Panel,
		BackgroundTransparency = 0.1,
		Parent = parent,
	})
	Ui.stroke(
		button,
		if tier then tier.color elseif item then Ui.Colors.Accent else Ui.Colors.Muted,
		1,
		if tier then 0.3 elseif item then 0.55 else 0.75
	)
	if tier then
		-- Faixa da raridade à esquerda
		Ui.frame({
			BackgroundColor3 = tier.color,
			Size = UDim2.new(0, 3, 1, 0),
			Parent = button,
		})
	end
	Ui.label({
		Text = Ui.upper(caption),
		TextSize = 11,
		TextColor3 = Ui.Colors.Muted,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 14),
		Parent = button,
	})
	Ui.label({
		Text = if item then item.name else "— vazio —",
		Font = Ui.FontBold,
		TextSize = 16,
		TextColor3 = if tier then tier.color elseif item then Ui.Colors.Text else Ui.Colors.Muted,
		Position = UDim2.fromOffset(10, 18),
		Size = UDim2.new(1, -20, 0, 18),
		Parent = button,
	})
	if item then
		Ui.label({
			Text = describe(item, uid),
			TextSize = 12,
			TextColor3 = Ui.Colors.Muted,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(10, 37),
			Size = UDim2.new(1, -20, 0, 36),
			Parent = button,
		})
	end
	button.Activated:Connect(onClick)
	return button
end

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
end

local function render()
	if not gui then
		return
	end
	clear(gearList)
	clear(weaponList)
	clear(backpackList)

	for index, slot in InventoryConfig.GearSlots do
		local item = InventoryState.getEquipped(slot)
		itemRow(gearList, index, InventoryConfig.SlotNames[slot], item, InventoryState.get().equipped[slot], function()
			if item then
				InventoryState.unequip(slot)
			end
		end)
	end

	for index, slot in InventoryConfig.WeaponSlots do
		local item = InventoryState.getEquipped(slot)
		itemRow(weaponList, index, InventoryConfig.SlotNames[slot], item, InventoryState.get().equipped[slot], function()
			if item then
				InventoryState.unequip(slot)
			end
		end)
	end

	local entries: { { uid: string, item: Item } } = {}
	for uid, item in InventoryState.getBackpack() do
		table.insert(entries, { uid = uid, item = item })
	end
	-- Mais raras primeiro, depois pelo nome
	local function rank(entry: { uid: string, item: Item }): number
		local roll = InventoryState.getRoll(entry.uid)
		return if roll then Rarity.get(roll.rarity).order else 0
	end
	table.sort(entries, function(a, b)
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then
			return ra > rb
		end
		if a.item.name ~= b.item.name then
			return a.item.name < b.item.name
		end
		return (tonumber(a.uid) or 0) < (tonumber(b.uid) or 0)
	end)
	for index, entry in entries do
		local caption = if entry.item.kind == "Weapon"
			then (if entry.item.slot == "Primary" then "Arma principal" else "Arma secundária")
			else InventoryConfig.SlotNames[entry.item.slot]
		itemRow(backpackList, index, caption, entry.item, entry.uid, function()
			InventoryState.equip(entry.uid)
		end)
	end
	backpackList.CanvasSize = UDim2.fromOffset(0, #entries * (ROW_HEIGHT + ROW_GAP))
end

-- Inventário ou outro menu em tela cheia aberto (bloqueia tiro, mira e HUD).
function InventoryMenu.isOpen(): boolean
	return open or externalOpen
end

-- Outro menu em tela cheia (bancada) avisa que abriu/fechou. Fecha o inventário.
function InventoryMenu.setExternalOpen(value: boolean)
	externalOpen = value
	if value and open then
		InventoryMenu.setOpen(false)
	end
	CameraController.setCursorFree(value or open)
end

function InventoryMenu.onToggled(callback: (boolean) -> ())
	table.insert(openListeners, callback)
end

function InventoryMenu.setDescriber(fn: (Item, string?) -> string)
	describe = fn
	render()
end

function InventoryMenu.setOpen(value: boolean)
	open = value
	if gui then
		gui.Enabled = value
	end
	CameraController.setCursorFree(value or externalOpen)
	if value then
		render()
	end
	for _, callback in openListeners do
		task.spawn(callback, value)
	end
end

function InventoryMenu.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	gui = Ui.new("ScreenGui", {
		Name = "InventoryMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20,
		Enabled = false,
	})

	local backdrop = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Parent = gui,
	})

	local window = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(980, 640),
		BackgroundTransparency = 1,
		Name = "Window",
		Parent = backdrop,
	})

	Ui.label({
		Text = "INVENTÁRIO",
		Font = Ui.FontBold,
		TextSize = 30,
		Size = UDim2.new(1, 0, 0, 36),
		Parent = window,
	})
	Ui.label({
		Text = "[I] ou [B] fechar   ·   clique num item equipado para guardar, num item da mochila para equipar",
		TextSize = 13,
		TextColor3 = Ui.Colors.Muted,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = window,
	})

	local body = Ui.frame({
		Name = "Body",
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, 0, 1, -70),
		BackgroundTransparency = 1,
		Parent = window,
	})

	local gearColumn = column("Equipamento", UDim2.fromOffset(0, 0), UDim2.new(0, 300, 1, 0), body)
	gearList = Ui.frame({
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1,
		Parent = gearColumn,
	})
	Ui.list(gearList, ROW_GAP)

	local weaponColumn = column("Armas", UDim2.fromOffset(320, 0), UDim2.new(0, 300, 1, 0), body)
	weaponList = Ui.frame({
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 3 * (ROW_HEIGHT + ROW_GAP)),
		BackgroundTransparency = 1,
		Parent = weaponColumn,
	})
	Ui.list(weaponList, ROW_GAP)

	-- Espaço livre abaixo das armas (o painel de atributos usa).
	local details = Ui.frame({
		Name = "Details",
		Position = UDim2.fromOffset(0, 36 + 3 * (ROW_HEIGHT + ROW_GAP) + 16),
		Size = UDim2.new(1, 0, 1, -(36 + 3 * (ROW_HEIGHT + ROW_GAP) + 16)),
		BackgroundTransparency = 1,
		Parent = weaponColumn,
	})
	details:SetAttribute("Slot", "Details")

	local backpackColumn = column("Mochila", UDim2.fromOffset(640, 0), UDim2.new(0, 340, 1, 0), body)
	backpackList = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Ui.Colors.Accent,
		CanvasSize = UDim2.new(),
		Parent = backpackColumn,
	})
	Ui.list(backpackList, ROW_GAP)

	gui.Parent = playerGui

	Input.bind("Inventory", InventoryConfig.ToggleKeys)
	Input.onPressed("Inventory", function()
		InventoryMenu.setOpen(not open)
	end)
	InventoryState.onChanged(render)
end

-- Janela do menu (para painéis extras, como o gerador de armas de teste).
function InventoryMenu.getWindow(): Frame?
	if not gui then
		return nil
	end
	local backdrop = gui:FindFirstChildOfClass("Frame")
	return if backdrop then backdrop:FindFirstChild("Window") :: Frame? else nil
end

-- Área abaixo das armas, para painéis extras dentro do menu.
function InventoryMenu.getDetailsArea(): Frame?
	if not gui then
		return nil
	end
	for _, descendant in gui:GetDescendants() do
		if descendant:IsA("Frame") and descendant:GetAttribute("Slot") == "Details" then
			return descendant
		end
	end
	return nil
end

return InventoryMenu
