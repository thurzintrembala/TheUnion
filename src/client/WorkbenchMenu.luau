--!strict
-- Menu da bancada de modificação (abre pelo prompt da bancada, tecla E).
--   Esquerda: armas e equipamentos do jogador (equipados primeiro), na cor da raridade
--   Centro:   números do item escolhido; passar o mouse numa peça mostra a diferença
--   Direita:  encaixes: quatro nas armas (cano, pente, mira, coronha), um nos
--             equipamentos (módulo), com as peças disponíveis
-- Clicar numa peça a coloca (clicar de novo, ou em "Tirar peça", tira). Trocar é grátis.
-- Fecha no botão, apertando E de novo ou se afastando da bancada.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GearMods = require(Shared:WaitForChild("GearMods"))
local GearRolls = require(Shared:WaitForChild("GearRolls"))
local InventoryConfig = require(Shared:WaitForChild("InventoryConfig"))
local Items = require(Shared:WaitForChild("Items"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local WeaponMods = require(Shared:WaitForChild("WeaponMods"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Item = Items.Item
type Roll = WeaponRolls.Roll

local WorkbenchMenu = {}

local BenchCfg = WeaponMods.Bench
local POSITIVE = Color3.fromRGB(120, 220, 120)
local NEGATIVE = Color3.fromRGB(235, 96, 84)

local player = Players.LocalPlayer
local gui: ScreenGui
local weaponList: ScrollingFrame
local statsArea: Frame
local slotsArea: Frame
local open = false
local selectedUid: string? = nil
local hover: { slot: string, mod: string? }? = nil
local benchPart: BasePart? = nil
local remote: RemoteEvent? = nil

-- Números da arma mostrados na bancada (sem os stats do personagem).
type Numbers = { [string]: number }
local ROWS = {
	{ key = "damage", name = "Dano", fmt = "int", better = 1 },
	{ key = "mag", name = "Pente", fmt = "int", better = 1 },
	{ key = "rpm", name = "Cadência (disparos/min)", fmt = "int", better = 1 },
	{ key = "reload", name = "Recarga (s)", fmt = "sec", better = -1 },
	{ key = "accuracy", name = "Precisão", fmt = "pct", better = 1 },
	{ key = "stability", name = "Estabilidade", fmt = "pct", better = 1 },
	{ key = "range", name = "Alcance (studs)", fmt = "int", better = 1 },
	{ key = "crit", name = "Chance de crítico", fmt = "pct", better = 1 },
	{ key = "headshot", name = "Dano na cabeça", fmt = "pct", better = 1 },
}

local function numbers(item: Item, roll: Roll?): Numbers?
	local weapon, stats = WeaponRolls.resolve(item, roll)
	if not weapon then
		return nil
	end
	local function clamped(key: string): number
		local value = stats[key] or 0
		local floor = WeaponRolls.Min[key]
		return if floor then math.max(value, floor) else value
	end
	local baseReload = if weapon.shellReload
		then (weapon.reloadStart or 0) + (weapon.shellTime or 0.5) * weapon.magSize
		else weapon.reloadTime
	return {
		damage = weapon.damage * weapon.pellets,
		mag = weapon.magSize,
		rpm = weapon.rpm * (1 + clamped("RateOfFire")),
		reload = baseReload / (1 + clamped("ReloadSpeed")),
		accuracy = clamped("Accuracy"),
		stability = clamped("Stability"),
		range = weapon.range,
		crit = stats.CritChance or 0,
		headshot = stats.HeadshotDamage or 0,
	}
end

local function format(fmt: string, value: number): string
	if fmt == "pct" then
		return string.format("%+.1f%%", value * 100)
	elseif fmt == "sec" then
		return string.format("%.2f", value)
	end
	return StatsConfig.thousands(value)
end

local function modText(stats: { [string]: number }): string
	local keys = {}
	for key in stats do
		table.insert(keys, key)
	end
	-- Bônus primeiro
	table.sort(keys, function(a, b)
		return stats[a] > stats[b]
	end)
	local parts = {}
	for _, key in keys do
		local value = stats[key]
		local text = if StatsConfig.Percent[key]
			then string.format("%+d%%", math.floor(value * 100 + 0.5))
			else (if value >= 0 then "+" else "−") .. StatsConfig.format(key, math.abs(value))
		table.insert(parts, text .. " " .. (StatsConfig.Names[key] or key))
	end
	return table.concat(parts, "   ")
end

-- Encaixes de um item: armas têm quatro, equipamentos um.
type SlotDef = { slot: string, name: string, choices: { { id: string, name: string, stats: { [string]: number } } } }
local function slotDefs(item: Item): { SlotDef }
	local result: { SlotDef } = {}
	if item.kind == "Weapon" then
		for _, slot in WeaponMods.Slots do
			local choices = {}
			for _, mod in WeaponMods.options(slot, item.weaponClass) do
				table.insert(choices, { id = mod.id, name = mod.name, stats = mod.stats })
			end
			table.insert(result, { slot = slot, name = WeaponMods.SlotNames[slot], choices = choices })
		end
	else
		local choices = {}
		for _, mod in GearMods.options(item.slot) do
			table.insert(choices, { id = mod.id, name = mod.name, stats = mod.stats })
		end
		table.insert(result, { slot = GearMods.Slot, name = GearMods.SlotName, choices = choices })
	end
	return result
end

local function selected(): (Item?, Roll?)
	local uid = selectedUid
	if not uid then
		return nil, nil
	end
	local id = InventoryState.get().items[uid]
	local item = if id then Items.get(id) else nil
	return item, InventoryState.getRoll(uid)
end

local function withMod(roll: Roll, slot: string, modId: string?): Roll
	local copy = table.clone(roll)
	local mods = table.clone(roll.mods or {})
	mods[slot] = modId :: string?
	copy.mods = mods
	return copy
end

local function clearChildren(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local renderStats: () -> ()

-- Lista das armas: equipadas primeiro (na ordem dos slots), depois a mochila por raridade.
local function weaponEntries(): { { uid: string, item: Item, roll: Roll?, caption: string } }
	local result = {}
	local state = InventoryState.get()
	local seen: { [string]: boolean } = {}
	local equippedSlots = table.clone(InventoryConfig.WeaponSlots) :: { string }
	for _, slot in InventoryConfig.GearSlots do
		table.insert(equippedSlots, slot)
	end
	for _, slot in equippedSlots do
		local uid = state.equipped[slot]
		local id = if uid then state.items[uid] else nil
		local item = if id then Items.get(id) else nil
		if uid and item then
			seen[uid] = true
			table.insert(result, { uid = uid, item = item, roll = state.rolls[uid], caption = InventoryConfig.SlotNames[slot] })
		end
	end
	local backpack = {}
	for uid, id in state.items do
		local item = Items.get(id)
		if item and not seen[uid] then
			local caption = if item.kind == "Weapon" then "Mochila" else "Mochila · " .. InventoryConfig.SlotNames[item.slot]
			table.insert(backpack, { uid = uid, item = item, roll = state.rolls[uid], caption = caption })
		end
	end
	table.sort(backpack, function(a, b)
		-- Armas antes dos equipamentos
		if a.item.kind ~= b.item.kind then
			return a.item.kind == "Weapon"
		end
		local ra = if a.roll then Rarity.get(a.roll.rarity).order else 0
		local rb = if b.roll then Rarity.get(b.roll.rarity).order else 0
		if ra ~= rb then
			return ra > rb
		end
		return (tonumber(a.uid) or 0) < (tonumber(b.uid) or 0)
	end)
	for _, entry in backpack do
		table.insert(result, entry)
	end
	return result
end

local function renderWeapons()
	clearChildren(weaponList)
	local entries = weaponEntries()
	if not selectedUid or not InventoryState.get().items[selectedUid] then
		selectedUid = if entries[1] then entries[1].uid else nil
	end
	for index, entry in entries do
		local tier = Rarity.get(entry.roll and entry.roll.rarity)
		local isSelected = entry.uid == selectedUid
		local button = Ui.button({
			LayoutOrder = index,
			Size = UDim2.new(1, -6, 0, 50),
			BackgroundColor3 = if isSelected then Color3.fromRGB(52, 58, 66) else Ui.Colors.Panel,
			BackgroundTransparency = 0.1,
			Parent = weaponList,
		})
		Ui.stroke(button, tier.color, 1, if isSelected then 0 else 0.6)
		Ui.frame({ BackgroundColor3 = tier.color, Size = UDim2.new(0, 3, 1, 0), Parent = button })
		Ui.label({
			Text = Ui.upper(entry.caption .. "  ·  " .. tier.name),
			TextSize = 10,
			TextColor3 = Ui.Colors.Muted,
			Position = UDim2.fromOffset(10, 5),
			Size = UDim2.new(1, -16, 0, 12),
			Parent = button,
		})
		Ui.label({
			Text = entry.item.name,
			Font = Ui.FontBold,
			TextSize = 15,
			TextColor3 = tier.color,
			Position = UDim2.fromOffset(10, 19),
			Size = UDim2.new(1, -16, 0, 16),
			Parent = button,
		})
		local modCount = 0
		for _ in (entry.roll and entry.roll.mods) or {} do
			modCount += 1
		end
		Ui.label({
			Text = if entry.item.kind == "Weapon"
				then string.format("%d/4 peças", modCount)
				else string.format("%d/1 módulo", modCount),
			TextSize = 11,
			TextColor3 = Ui.Colors.Muted,
			Position = UDim2.fromOffset(10, 35),
			Size = UDim2.new(1, -16, 0, 12),
			Parent = button,
		})
		button.Activated:Connect(function()
			selectedUid = entry.uid
			hover = nil
			WorkbenchMenu.render()
		end)
	end
	weaponList.CanvasSize = UDim2.fromOffset(0, #entries * 54)
end

renderStats = function()
	clearChildren(statsArea)
	local item, roll = selected()
	if not item or not roll then
		return
	end
	local tier = Rarity.get(roll.rarity)
	Ui.label({
		Text = item.name,
		Font = Ui.FontBold,
		TextSize = 20,
		TextColor3 = tier.color,
		Size = UDim2.new(1, 0, 0, 24),
		Parent = statsArea,
	})
	Ui.label({
		Text = Ui.upper(tier.name)
			.. (if item.kind == "Weapon" then "  ·  números da arma (sem os seus atributos)" else "  ·  atributos da peça"),
		TextSize = 11,
		TextColor3 = Ui.Colors.Muted,
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = statsArea,
	})
	if item.kind ~= "Weapon" then
		-- Equipamento: atributos da peça, com a prévia do módulo
		local currentStats = GearRolls.resolve(item, roll)
		local h = hover
		local previewStats = if h then GearRolls.resolve(item, withMod(roll, h.slot, h.mod)) else nil
		local index = 0
		for _, key in StatsConfig.Keys do
			local value = currentStats[key] or 0
			local after = if previewStats then previewStats[key] or 0 else value
			if value == 0 and after == 0 then
				continue
			end
			index += 1
			local y = 50 + (index - 1) * 26
			Ui.frame({
				BackgroundColor3 = Ui.Colors.PanelLight,
				BackgroundTransparency = if index % 2 == 0 then 0.6 else 0.85,
				Position = UDim2.fromOffset(0, y),
				Size = UDim2.new(1, 0, 0, 24),
				Parent = statsArea,
			})
			Ui.label({
				Text = StatsConfig.Names[key],
				TextSize = 13,
				TextColor3 = Ui.Colors.Muted,
				Position = UDim2.fromOffset(8, y),
				Size = UDim2.new(0.6, -8, 0, 24),
				Parent = statsArea,
			})
			local text = StatsConfig.format(key, value)
			local color = Ui.Colors.Text
			if math.abs(after - value) > 1e-6 then
				text = text .. "  →  " .. StatsConfig.format(key, after)
				color = if after > value then POSITIVE else NEGATIVE
			end
			Ui.label({
				Text = text,
				Font = Ui.FontBold,
				TextSize = 14,
				TextColor3 = color,
				TextXAlignment = Enum.TextXAlignment.Right,
				Position = UDim2.new(0.4, 0, 0, y),
				Size = UDim2.new(0.6, -8, 0, 24),
				Parent = statsArea,
			})
		end
		return
	end
	local current = numbers(item, roll)
	local h = hover
	local preview = if h then numbers(item, withMod(roll, h.slot, h.mod)) else nil
	if not current then
		return
	end
	for index, row in ROWS do
		local y = 50 + (index - 1) * 26
		Ui.frame({
			BackgroundColor3 = Ui.Colors.PanelLight,
			BackgroundTransparency = if index % 2 == 0 then 0.6 else 0.85,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 24),
			Parent = statsArea,
		})
		Ui.label({
			Text = row.name,
			TextSize = 13,
			TextColor3 = Ui.Colors.Muted,
			Position = UDim2.fromOffset(8, y),
			Size = UDim2.new(0.6, -8, 0, 24),
			Parent = statsArea,
		})
		local value = current[row.key]
		local text = format(row.fmt, value)
		local color = Ui.Colors.Text
		if preview then
			local after = preview[row.key]
			if math.abs(after - value) > 1e-6 then
				text = text .. "  →  " .. format(row.fmt, after)
				local better = (after - value) * row.better > 0
				color = if better then POSITIVE else NEGATIVE
			end
		end
		Ui.label({
			Text = text,
			Font = Ui.FontBold,
			TextSize = 14,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(0.4, 0, 0, y),
			Size = UDim2.new(0.6, -8, 0, 24),
			Parent = statsArea,
		})
	end
	-- Stats sorteados da arma
	local lines = {}
	for _, stat in roll.stats do
		table.insert(lines, string.format("+%s %s", StatsConfig.format(stat.key, stat.value), StatsConfig.Names[stat.key] or stat.key))
	end
	Ui.label({
		Text = if #lines > 0 then "Stats da arma:  " .. table.concat(lines, "  ·  ") else "Sem stats sorteados",
		TextSize = 12,
		TextColor3 = Ui.Colors.Muted,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 50 + #ROWS * 26 + 8),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = statsArea,
	})
end

local function setMod(slot: string, modId: string?)
	local uid = selectedUid
	if remote and uid then
		remote:FireServer({ action = "setMod", uid = uid, slot = slot, mod = modId })
	end
end

local function renderSlots()
	clearChildren(slotsArea)
	local item, roll = selected()
	if not item or not roll then
		return
	end
	local y = 0
	for _, def in slotDefs(item) do
		local slot = def.slot
		local current = roll.mods and roll.mods[slot]
		Ui.label({
			Text = Ui.upper(def.name),
			Font = Ui.FontBold,
			TextSize = 13,
			TextColor3 = Ui.Colors.Accent,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 18),
			Parent = slotsArea,
		})
		-- Tirar a peça do encaixe
		if current then
			local remove = Ui.button({
				Text = "Tirar peça",
				TextSize = 11,
				TextColor3 = Ui.Colors.Muted,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, y),
				Size = UDim2.fromOffset(80, 18),
				BackgroundColor3 = Ui.Colors.Panel,
				Parent = slotsArea,
			})
			remove.MouseEnter:Connect(function()
				hover = { slot = slot, mod = nil }
				renderStats()
			end)
			remove.MouseLeave:Connect(function()
				hover = nil
				renderStats()
			end)
			remove.Activated:Connect(function()
				setMod(slot, nil)
			end)
		end
		y += 21
		local choices: { { id: string, name: string, text: string } } = {}
		for _, choice in def.choices do
			table.insert(choices, { id = choice.id, name = choice.name, text = modText(choice.stats) })
		end
		for _, choice in choices do
			local active = choice.id == current
			local button = Ui.button({
				Size = UDim2.new(1, 0, 0, 29),
				Position = UDim2.fromOffset(0, y),
				BackgroundColor3 = if active then Color3.fromRGB(70, 48, 30) else Ui.Colors.Panel,
				BackgroundTransparency = 0.1,
				AutoButtonColor = true,
				Parent = slotsArea,
			})
			Ui.stroke(button, if active then Ui.Colors.Accent else Ui.Colors.Muted, 1, if active then 0 else 0.8)
			Ui.label({
				Text = choice.name,
				Font = if active then Ui.FontBold else Ui.Font,
				TextSize = 13,
				TextColor3 = if active then Ui.Colors.Accent else Ui.Colors.Text,
				Position = UDim2.fromOffset(8, 1),
				Size = UDim2.new(1, -16, 0, 16),
				Parent = button,
			})
			Ui.label({
				Text = choice.text,
				TextSize = 11,
				TextColor3 = Ui.Colors.Muted,
				Position = UDim2.fromOffset(8, 15),
				Size = UDim2.new(1, -16, 0, 12),
				Parent = button,
			})
			local id = choice.id
			button.MouseEnter:Connect(function()
				hover = { slot = slot, mod = id }
				renderStats()
			end)
			button.MouseLeave:Connect(function()
				local h = hover
				if h and h.slot == slot and h.mod == id then
					hover = nil
					renderStats()
				end
			end)
			button.Activated:Connect(function()
				-- Clicar na peça que já está colocada tira a peça
				setMod(slot, if active then nil else id)
			end)
			y += 32
		end
		y += 10
	end
end

function WorkbenchMenu.render()
	if not gui or not open then
		return
	end
	renderWeapons()
	renderStats()
	renderSlots()
end

function WorkbenchMenu.isOpen(): boolean
	return open
end

function WorkbenchMenu.setOpen(value: boolean, part: BasePart?)
	open = value
	benchPart = if value then part else nil
	hover = nil
	if gui then
		gui.Enabled = value
	end
	InventoryMenu.setExternalOpen(value)
	if value then
		WorkbenchMenu.render()
	end
end

function WorkbenchMenu.start()
	local folder = ReplicatedStorage:WaitForChild("WorkbenchRemotes")
	remote = folder:WaitForChild("WorkbenchAction") :: RemoteEvent

	gui = Ui.new("ScreenGui", {
		Name = "WorkbenchMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 21,
		Enabled = false,
	})
	local backdrop = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Parent = gui,
	})
	local window = Ui.frame({
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(980, 640),
		BackgroundTransparency = 1,
		Parent = backdrop,
	})
	Ui.label({
		Text = "BANCADA",
		Font = Ui.FontBold,
		TextSize = 30,
		Size = UDim2.new(1, 0, 0, 36),
		Parent = window,
	})
	Ui.label({
		Text = "[E] fechar   ·   cada peça dá um bônus em troca de uma penalidade   ·   trocar é grátis",
		TextSize = 13,
		TextColor3 = Ui.Colors.Muted,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = window,
	})
	local close = Ui.button({
		Text = "Fechar",
		TextSize = 14,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 4),
		Size = UDim2.fromOffset(90, 28),
		Parent = window,
	})
	close.Activated:Connect(function()
		WorkbenchMenu.setOpen(false)
	end)

	local function column(title: string, x: number, width: number): Frame
		local holder = Ui.frame({
			Position = UDim2.fromOffset(x, 70),
			Size = UDim2.new(0, width, 1, -70),
			BackgroundTransparency = 1,
			Parent = window,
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

	local weaponsColumn = column("Itens", 0, 260)
	weaponList = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Ui.Colors.Accent,
		CanvasSize = UDim2.new(),
		Parent = weaponsColumn,
	})
	Ui.list(weaponList, 4)

	local statsColumn = column("Detalhes", 280, 340)
	statsArea = Ui.frame({
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1,
		Parent = statsColumn,
	})

	local slotsColumn = column("Peças", 640, 340)
	slotsArea = Ui.frame({
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1,
		Parent = slotsColumn,
	})

	gui.Parent = player:WaitForChild("PlayerGui")

	-- O prompt da bancada abre e fecha o menu
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
		if who ~= player or prompt.Name ~= BenchCfg.PromptName then
			return
		end
		local parent = prompt.Parent
		WorkbenchMenu.setOpen(not open, if parent and parent:IsA("BasePart") then parent else nil)
	end)
	-- Se afastar da bancada fecha o menu
	RunService.Heartbeat:Connect(function()
		local part = benchPart
		if not open or not part then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or (root.Position - part.Position).Magnitude > BenchCfg.UseDistance then
			WorkbenchMenu.setOpen(false)
		end
	end)
	InventoryState.onChanged(WorkbenchMenu.render)
end

return WorkbenchMenu
