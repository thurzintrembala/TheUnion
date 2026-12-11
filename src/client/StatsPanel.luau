--!strict
-- Atributos no menu de inventário: cada item mostra o que soma, e o painel "Atributos"
-- mostra o total do personagem (lido dos atributos TU_Stat_* do Player).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared:WaitForChild("Items"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Item = Items.Item

local StatsPanel = {}

local player = Players.LocalPlayer
local valueLabels: { [string]: TextLabel } = {}

function StatsPanel.get(key: string): number
	local value = player:GetAttribute(StatsConfig.AttributePrefix .. key)
	return if typeof(value) == "number" then value else (StatsConfig.Base[key] or 0)
end

local function describe(item: Item): string
	local stats = item.stats
	if not stats then
		return item.description or ""
	end
	local parts = {}
	for _, key in StatsConfig.Keys do
		local value = stats[key]
		if value then
			table.insert(parts, string.format("+%s %s", StatsConfig.format(key, value), StatsConfig.Names[key]))
		end
	end
	return table.concat(parts, "  ·  ")
end

local function refresh()
	for key, label in valueLabels do
		label.Text = StatsConfig.format(key, StatsPanel.get(key))
	end
end

function StatsPanel.start()
	InventoryMenu.setDescriber(describe)

	local area = InventoryMenu.getDetailsArea()
	if area then
		Ui.label({
			Text = "ATRIBUTOS",
			Font = Ui.FontBold,
			TextSize = 15,
			TextColor3 = Ui.Colors.Accent,
			Size = UDim2.new(1, 0, 0, 24),
			Parent = area,
		})
		Ui.frame({
			BackgroundColor3 = Ui.Colors.Accent,
			Size = UDim2.new(1, 0, 0, 2),
			Position = UDim2.fromOffset(0, 26),
			Parent = area,
		})
		local list = Ui.frame({
			Position = UDim2.fromOffset(0, 36),
			Size = UDim2.new(1, 0, 1, -36),
			BackgroundTransparency = 1,
			Parent = area,
		})
		Ui.list(list, 4)
		for index, key in StatsConfig.Keys do
			local row = Ui.frame({
				LayoutOrder = index,
				Size = UDim2.new(1, 0, 0, 24),
				BackgroundTransparency = 1,
				Parent = list,
			})
			local color = if key == "Shield"
				then Ui.Colors.Shield
				elseif key == "Health" then Ui.Colors.Health
				else Ui.Colors.Text
			Ui.label({
				Text = StatsConfig.Names[key],
				TextSize = 15,
				TextColor3 = Ui.Colors.Muted,
				Size = UDim2.new(0.6, 0, 1, 0),
				Parent = row,
			})
			valueLabels[key] = Ui.label({
				Text = "",
				Font = Ui.FontBold,
				TextSize = 16,
				TextColor3 = color,
				TextXAlignment = Enum.TextXAlignment.Right,
				Position = UDim2.fromScale(0.6, 0),
				Size = UDim2.new(0.4, 0, 1, 0),
				Parent = row,
			})
		end
	end

	for _, key in StatsConfig.Keys do
		player:GetAttributeChangedSignal(StatsConfig.AttributePrefix .. key):Connect(refresh)
	end
	refresh()
end

return StatsPanel
