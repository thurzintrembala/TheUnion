--!strict
-- HUD de combate, no estilo dos looter-shooters táticos:
--   Canto inferior esquerdo: escudo (barra segmentada, azul) por cima da vida (barra
--   vermelha fina), com os números.
--   Canto inferior direito: munição da arma na mão (pente grande, reserva ao lado), nome
--   da arma, barra de recarga e um mini menu com a silhueta das três armas equipadas,
--   com a da mão destacada.
-- Tudo em Frames (as silhuetas usam os blocos de WeaponShapes), sem imagens externas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local WeaponShapes = require(Shared:WaitForChild("WeaponShapes"))
local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local InventoryState = require(script.Parent:WaitForChild("InventoryState"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type SlotCard = {
	frame: Frame,
	stroke: UIStroke,
	silhouette: Frame,
	key: TextLabel,
	ammo: TextLabel,
	class: string?,
}

local CombatHud = {}

local WEAPON_SLOTS = { "Primary1", "Primary2", "Secondary" }
local SLOT_KEYS = { Primary1 = "1", Primary2 = "2", Secondary = "3" }
local SHIELD_SEGMENTS = 6

local player = Players.LocalPlayer
local gui: ScreenGui
local shieldFill: Frame
local healthFill: Frame
local shieldText: TextLabel
local healthText: TextLabel
local magText: TextLabel
local reserveText: TextLabel
local weaponName: TextLabel
local reloadBack: Frame
local reloadFill: Frame
local cards: { [string]: SlotCard } = {}

-- Desenha a silhueta lateral da arma dentro de `box`, com o cano para a direita.
-- Devolve false se a caixa ainda não tem tamanho na tela (tenta de novo depois).
local function drawSilhouette(box: Frame, class: string?): boolean
	local boxSize = box.AbsoluteSize
	if boxSize.X <= 0 or boxSize.Y <= 0 then
		return false
	end
	for _, child in box:GetChildren() do
		child:Destroy()
	end
	local shape = if class then WeaponShapes.get(class) else nil
	if not shape then
		return true
	end
	-- Vista de lado: x = -Z (frente à direita), y = -Y (tela cresce para baixo)
	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, block in shape.blocks do
		local x, y = -block.position.Z, -block.position.Y
		local w, h = block.size.Z, block.size.Y
		minX = math.min(minX, x - w / 2)
		maxX = math.max(maxX, x + w / 2)
		minY = math.min(minY, y - h / 2)
		maxY = math.max(maxY, y + h / 2)
	end
	local width = boxSize.X
	local height = boxSize.Y
	local scale = math.min(width / (maxX - minX), height / (maxY - minY)) * 0.92
	local offsetX = (width - (maxX - minX) * scale) / 2
	local offsetY = (height - (maxY - minY) * scale) / 2
	for _, block in shape.blocks do
		local x, y = -block.position.Z, -block.position.Y
		Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(offsetX + (x - minX) * scale, offsetY + (y - minY) * scale),
			Size = UDim2.fromOffset(math.max(block.size.Z * scale, 2), math.max(block.size.Y * scale, 2)),
			Rotation = -(block.tilt or 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = box,
		})
	end
	return true
end

local function buildStatus(parent: Instance)
	local panel = Ui.frame({
		Name = "Status",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 36, 1, -36),
		Size = UDim2.fromOffset(330, 54),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	Ui.label({
		Text = Ui.upper(player.DisplayName),
		Font = Ui.FontBold,
		TextSize = 13,
		TextColor3 = Ui.Colors.Text,
		TextStrokeTransparency = 0.6,
		Size = UDim2.new(1, 0, 0, 16),
		Parent = panel,
	})

	-- Escudo: segmentos em cima, cobrindo a vida
	local shieldBack = Ui.frame({
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundColor3 = Color3.fromRGB(14, 18, 24),
		BackgroundTransparency = 0.35,
		Parent = panel,
	})
	Ui.stroke(shieldBack, Color3.new(0, 0, 0), 1, 0.5)
	shieldFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Shield,
		Parent = shieldBack,
	})
	Ui.new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 225, 255)),
		Rotation = 90,
		Parent = shieldFill,
	})
	for index = 1, SHIELD_SEGMENTS - 1 do
		Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(index / SHIELD_SEGMENTS, 0),
			Size = UDim2.new(0, 3, 1, 0),
			BackgroundColor3 = Color3.fromRGB(14, 18, 24),
			ZIndex = 2,
			Parent = shieldBack,
		})
	end
	shieldText = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 8, 0.5, 0),
		Size = UDim2.fromOffset(90, 16),
		TextSize = 17,
		Font = Ui.FontBold,
		TextColor3 = Ui.Colors.Shield,
		TextStrokeTransparency = 0.6,
		Parent = shieldBack,
	})

	-- Vida: barra fina logo abaixo
	local healthBack = Ui.frame({
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = Color3.fromRGB(14, 18, 24),
		BackgroundTransparency = 0.35,
		Parent = panel,
	})
	Ui.stroke(healthBack, Color3.new(0, 0, 0), 1, 0.5)
	healthFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Health,
		Parent = healthBack,
	})
	healthText = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 8, 0.5, 0),
		Size = UDim2.fromOffset(90, 14),
		TextSize = 15,
		Font = Ui.FontBold,
		TextColor3 = Ui.Colors.Health,
		TextStrokeTransparency = 0.6,
		Parent = healthBack,
	})
end

local function buildWeapons(parent: Instance)
	local panel = Ui.frame({
		Name = "Weapons",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -36, 1, -36),
		Size = UDim2.fromOffset(300, 170),
		BackgroundTransparency = 1,
		Parent = parent,
	})

	-- Munição
	magText = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -86, 0, 0),
		Size = UDim2.fromOffset(120, 44),
		Font = Ui.FontBold,
		TextSize = 44,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextStrokeTransparency = 0.6,
		Parent = panel,
	})
	reserveText = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 14),
		Size = UDim2.fromOffset(80, 26),
		TextSize = 22,
		TextColor3 = Ui.Colors.Muted,
		TextStrokeTransparency = 0.6,
		Parent = panel,
	})
	weaponName = Ui.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 45),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 16,
		Font = Ui.FontBold,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Ui.Colors.Text,
		TextStrokeTransparency = 0.6,
		Parent = panel,
	})
	reloadBack = Ui.frame({
		Position = UDim2.new(0, 0, 0, 64),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = Color3.fromRGB(14, 18, 24),
		BackgroundTransparency = 0.4,
		Visible = false,
		Parent = panel,
	})
	reloadFill = Ui.frame({
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Ui.Colors.Accent,
		Parent = reloadBack,
	})

	-- Mini menu das armas equipadas
	local list = Ui.frame({
		Position = UDim2.fromOffset(0, 74),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	Ui.list(list, 6, true)
	for index, slot in WEAPON_SLOTS do
		local width = if slot == "Secondary" then 76 else 106
		local frame = Ui.frame({
			LayoutOrder = index,
			Size = UDim2.fromOffset(width, 52),
			BackgroundColor3 = Ui.Colors.Panel,
			BackgroundTransparency = 0.3,
			Parent = list,
		})
		local stroke = Ui.stroke(frame, Ui.Colors.Muted, 1, 0.6)
		local silhouette = Ui.frame({
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.new(1, -12, 1, -18),
			BackgroundTransparency = 1,
			Parent = frame,
		})
		local key = Ui.label({
			Position = UDim2.new(0, 5, 1, -14),
			Size = UDim2.fromOffset(20, 14),
			TextSize = 13,
			Font = Ui.FontBold,
			TextColor3 = Ui.Colors.Muted,
			Text = SLOT_KEYS[slot],
			Parent = frame,
		})
		local ammo = Ui.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -5, 1, -14),
			Size = UDim2.fromOffset(70, 14),
			TextSize = 13,
			Font = Ui.FontBold,
			TextColor3 = Ui.Colors.Text,
			TextStrokeTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = frame,
		})
		cards[slot] = { frame = frame, stroke = stroke, silhouette = silhouette, key = key, ammo = ammo, class = nil }
	end
end

local function step()
	gui.Enabled = not InventoryMenu.isOpen()

	-- Escudo e vida
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local shield = if character then character:GetAttribute(StatsConfig.ShieldAttribute) else nil
	local maxShield = if character then character:GetAttribute(StatsConfig.MaxShieldAttribute) else nil
	local shieldValue = if typeof(shield) == "number" then shield else 0
	local shieldMax = if typeof(maxShield) == "number" then maxShield else 0
	shieldFill.Size = UDim2.fromScale(if shieldMax > 0 then math.clamp(shieldValue / shieldMax, 0, 1) else 0, 1)
	shieldText.Text = StatsConfig.thousands(shieldValue)
	local health = if humanoid then humanoid.Health else 0
	local maxHealth = if humanoid then humanoid.MaxHealth else 1
	healthFill.Size = UDim2.fromScale(math.clamp(health / math.max(maxHealth, 1), 0, 1), 1)
	healthText.Text = StatsConfig.thousands(health)

	-- Arma na mão
	local active = CombatClient.getActiveSlot()
	local weapon = CombatClient.getWeapon()
	if active and weapon then
		local mag, reserve = CombatClient.getAmmo(active)
		magText.Text = tostring(mag)
		magText.TextColor3 = if mag <= math.ceil(weapon.magSize * 0.25) then Ui.Colors.Health else Ui.Colors.Text
		reserveText.Text = if reserve == math.huge then "/ ∞" else "/ " .. tostring(reserve)
		local item = InventoryState.getEquipped(active)
		weaponName.Text = Ui.upper(if item then item.name else weapon.displayClass)
	else
		magText.Text = ""
		reserveText.Text = ""
		weaponName.Text = ""
	end
	local progress = CombatClient.getReloadProgress()
	reloadBack.Visible = progress ~= nil
	if progress then
		reloadFill.Size = UDim2.fromScale(progress, 1)
	end

	-- Mini menu
	for _, slot in WEAPON_SLOTS do
		local card = cards[slot]
		local slotWeapon = CombatClient.getWeaponIn(slot)
		local class = if slotWeapon then slotWeapon.class else nil
		if class ~= card.class and drawSilhouette(card.silhouette, class) then
			card.class = class
		end
		local isActive = slot == active
		local color = if isActive then Ui.Colors.Accent else Ui.Colors.Muted
		card.stroke.Color = color
		card.stroke.Transparency = if isActive then 0 else 0.6
		card.stroke.Thickness = if isActive then 2 else 1
		card.frame.BackgroundTransparency = if isActive then 0.15 else 0.35
		card.key.TextColor3 = color
		for _, block in card.silhouette:GetChildren() do
			if block:IsA("Frame") then
				block.BackgroundColor3 = if isActive then Color3.new(1, 1, 1) else Ui.Colors.Muted
				block.BackgroundTransparency = if class == nil then 1 elseif isActive then 0 else 0.35
			end
		end
		if slotWeapon then
			local mag, reserve = CombatClient.getAmmo(slot)
			card.ammo.Text = if reserve == math.huge then tostring(mag) else string.format("%d/%d", mag, reserve)
		else
			card.ammo.Text = "—"
		end
	end
end

function CombatHud.start()
	gui = Ui.new("ScreenGui", {
		Name = "CombatHud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,
	})
	buildStatus(gui)
	buildWeapons(gui)
	gui.Parent = player:WaitForChild("PlayerGui")
	RunService.RenderStepped:Connect(step)
end

return CombatHud
