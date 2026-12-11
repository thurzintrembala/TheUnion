--!strict
-- Atributos no menu de inventário: cada item mostra o que soma, e o painel "Atributos"
-- mostra o total do personagem (lido dos atributos TU_Stat_* do Player).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GearMods = require(Shared:WaitForChild("GearMods"))
local GearRolls = require(Shared:WaitForChild("GearRolls"))
local Items = require(Shared:WaitForChild("Items"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local Talents = require(Shared:WaitForChild("Talents"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Item = Items.Item

local StatsPanel = {}

local player = Players.LocalPlayer
local valueLabels: { [string]: TextLabel } = {}

function StatsPanel.get(key: string): number
	local value = player:GetAttribute(StatsConfig.AttributePrefix .. key)
	return if typeof(value) == "number" then value else (StatsConfig.Base[key] or 0)
end

-- Arma: stats globais (dano, pente) e os stats sorteados da cópia.
local function describeWeapon(item: Item, uid: string?): string
	local roll = if uid then InventoryState.getRoll(uid) else nil
	local weapon = WeaponRolls.resolve(item, roll)
	if not weapon then
		return item.description or ""
	end
	local parts = {
		"Dano " .. StatsConfig.thousands(weapon.damage) .. (if weapon.pellets > 1 then " ×" .. weapon.pellets else ""),
		"Pente " .. weapon.magSize,
	}
	if roll then
		for _, stat in roll.stats do
			table.insert(
				parts,
				string.format("+%s %s", StatsConfig.format(stat.key, stat.value), StatsConfig.Names[stat.key] or stat.key)
			)
		end
		local talent = Talents.get(roll.effect)
		if talent then
			table.insert(parts, "◆ " .. talent.name .. ": " .. talent.description)
		end
	end
	return table.concat(parts, "  ·  ")
end

local function describe(item: Item, uid: string?): string
	if item.kind == "Weapon" then
		return describeWeapon(item, uid)
	end
	local roll = if uid then InventoryState.getRoll(uid) else nil
	local stats = GearRolls.resolve(item, roll)
	if not next(stats) then
		return item.description or ""
	end
	local parts = {}
	for _, key in StatsConfig.Keys do
		local value = stats[key]
		if value and value ~= 0 then
			local sign = if value > 0 then "+" else "−"
			table.insert(parts, sign .. StatsConfig.format(key, math.abs(value)) .. " " .. StatsConfig.Names[key])
		end
	end
	if roll then
		local mod = GearMods.get(roll.mods and roll.mods[GearMods.Slot])
		if mod then
			table.insert(parts, "▣ " .. mod.name)
		end
		local talent = Talents.get(roll.effect)
		if talent then
			table.insert(parts, "◆ " .. talent.name .. ": " .. talent.description)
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
		-- Lista compacta e rolável (são muitos atributos)
		local list = Ui.new("ScrollingFrame", {
			Position = UDim2.fromOffset(0, 34),
			Size = UDim2.new(1, 0, 1, -34),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Ui.Colors.Accent,
			Parent = area,
		})
		Ui.list(list, 2)
		for index, key in StatsConfig.Keys do
			local row = Ui.frame({
				LayoutOrder = index,
				Size = UDim2.new(1, -6, 0, 19),
				BackgroundTransparency = 1,
				Parent = list,
			})
			local color = if key == "Shield"
				then Ui.Colors.Shield
				elseif key == "Health" then Ui.Colors.Health
				else Ui.Colors.Text
			Ui.label({
				Text = StatsConfig.Names[key],
				TextSize = 13,
				TextColor3 = Ui.Colors.Muted,
				Size = UDim2.new(0.6, 0, 1, 0),
				Parent = row,
			})
			valueLabels[key] = Ui.label({
				Text = "",
				Font = Ui.FontBold,
				TextSize = 14,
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
