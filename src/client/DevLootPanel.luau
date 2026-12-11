--!strict
-- Menu TEMPORÁRIO de testes, dentro do inventário: gera armas com o modelo e a raridade
-- escolhidos (rolagem sorteada pelo servidor) e esvazia a mochila. Só aparece onde o
-- servidor aceita (InventoryConfig.devGiveAllowed: no Studio).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local DevLootPanel = {}

-- Modelos que o menu oferece (id do item, rótulo curto)
local MODELS = {
	{ id = "WPN_AR", label = "Fuzil" },
	{ id = "WPN_SG", label = "Escopeta" },
	{ id = "WPN_PT", label = "Pistola" },
}

function DevLootPanel.start()
	local window = InventoryMenu.getWindow()
	if not window or not InventoryConfig.devGiveAllowed() then
		return
	end
	local selected = MODELS[1].id
	local modelButtons: { [string]: TextButton } = {}

	local bar = Ui.frame({
		Name = "DevLoot",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Size = UDim2.fromOffset(560, 28),
		BackgroundTransparency = 1,
		Parent = window,
	})
	Ui.list(bar, 4, true)

	Ui.label({
		LayoutOrder = 0,
		Text = "TESTE · GERAR ARMA",
		Font = Ui.FontBold,
		TextSize = 11,
		TextColor3 = Ui.Colors.Muted,
		Size = UDim2.fromOffset(112, 28),
		Parent = bar,
	})

	local function refresh()
		for id, button in modelButtons do
			button.BackgroundColor3 = if id == selected then Ui.Colors.Accent else Ui.Colors.PanelLight
		end
	end

	for index, model in MODELS do
		local item = Items.get(model.id)
		if not item then
			continue
		end
		local button = Ui.button({
			LayoutOrder = index,
			Text = model.label,
			TextSize = 12,
			Size = UDim2.fromOffset(62, 28),
			Parent = bar,
		})
		button.Activated:Connect(function()
			selected = model.id
			refresh()
		end)
		modelButtons[model.id] = button
	end

	for index, id in Rarity.Order do
		local tier = Rarity.get(id)
		local button = Ui.button({
			LayoutOrder = 10 + index,
			Text = "",
			BackgroundColor3 = tier.color,
			Size = UDim2.fromOffset(28, 28),
			Parent = bar,
		})
		button:SetAttribute("Rarity", id)
		button.Activated:Connect(function()
			InventoryState.devGive(selected, id)
		end)
	end

	local clear = Ui.button({
		LayoutOrder = 30,
		Text = "Limpar mochila",
		TextSize = 12,
		Size = UDim2.fromOffset(100, 28),
		Parent = bar,
	})
	clear.Activated:Connect(InventoryState.devClear)

	refresh()
end

return DevLootPanel
