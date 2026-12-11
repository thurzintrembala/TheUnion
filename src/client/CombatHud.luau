--!strict
-- HUD de combate pequena e minimalista, presa ao personagem: fica ao lado do ombro em que
-- a câmera está (troca de lado junto com o ombro, tecla Q) e acompanha o movimento.
--   Escudo (barra segmentada, azul-clara) por cima da vida (barra vermelha fina).
--   Munição do pente (grande) e da reserva, barra de recarga.
--   Silhuetas pequenas das três armas equipadas, com a da mão destacada.
-- Tudo em Frames (as silhuetas usam os blocos de WeaponShapes), sem imagens externas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local WeaponShapes = require(Shared:WaitForChild("WeaponShapes"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type SlotCard = {
	frame: Frame,
	silhouette: Frame,
	class: string?,
}

local CombatHud = {}

local WEAPON_SLOTS = { "Primary1", "Primary2", "Secondary" }
local SHIELD_SEGMENTS = 5
local WIDTH = 132
local HEIGHT = 46

-- Ponto do mundo onde a HUD se prende: ao lado do ombro, um pouco acima.
local SIDE_OFFSET = 1.2 -- studs para o lado do ombro da câmera
local UP_OFFSET = 0.4 -- studs acima do HumanoidRootPart (altura do peito, abaixo da mira)
local GAP = 30 -- pixels entre o ponto e a HUD (afasta do braço ao mirar)
local FOLLOW = 22 -- suavização do movimento na tela

local player = Players.LocalPlayer
local gui: ScreenGui
local panel: Frame
local shieldFill: Frame
local healthFill: Frame
local magText: TextLabel
local reserveText: TextLabel
local reloadFill: Frame
local reloadBack: Frame
local cards: { [string]: SlotCard } = {}
local screenPosition: Vector2? = nil
local side = 1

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

local function build()
	panel = Ui.frame({
		Name = "Panel",
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- Escudo por cima da vida
	local shieldBack = Ui.frame({
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = Color3.fromRGB(14, 18, 24),
		BackgroundTransparency = 0.4,
		Parent = panel,
	})
	shieldFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Shield,
		Parent = shieldBack,
	})
	for index = 1, SHIELD_SEGMENTS - 1 do
		Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(index / SHIELD_SEGMENTS, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundColor3 = Color3.fromRGB(14, 18, 24),
			ZIndex = 2,
			Parent = shieldBack,
		})
	end
	local healthBack = Ui.frame({
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = Color3.fromRGB(14, 18, 24),
		BackgroundTransparency = 0.4,
		Parent = panel,
	})
	healthFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Health,
		Parent = healthBack,
	})

	-- Munição
	magText = Ui.label({
		Position = UDim2.fromOffset(0, 11),
		Size = UDim2.fromOffset(34, 20),
		Font = Ui.FontBold,
		TextSize = 20,
		TextStrokeTransparency = 0.55,
		Parent = panel,
	})
	reserveText = Ui.label({
		Position = UDim2.fromOffset(34, 16),
		Size = UDim2.fromOffset(36, 14),
		TextSize = 12,
		TextColor3 = Ui.Colors.Muted,
		TextStrokeTransparency = 0.6,
		Parent = panel,
	})
	reloadBack = Ui.frame({
		Position = UDim2.fromOffset(0, 33),
		Size = UDim2.fromOffset(68, 2),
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

	-- Silhuetas das armas (à direita da munição)
	local list = Ui.frame({
		Position = UDim2.fromOffset(72, 12),
		Size = UDim2.fromOffset(WIDTH - 72, 32),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	for index, slot in WEAPON_SLOTS do
		local frame = Ui.frame({
			Position = UDim2.fromOffset(0, (index - 1) * 11),
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundTransparency = 1,
			Parent = list,
		})
		local silhouette = Ui.frame({
			Size = UDim2.fromScale(if slot == "Secondary" then 0.45 else 1, 1),
			BackgroundTransparency = 1,
			Parent = frame,
		})
		cards[slot] = { frame = frame, silhouette = silhouette, class = nil }
	end
end

local function placePanel(dt: number)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not camera or not root then
		panel.Visible = false
		return
	end
	local shoulder = CameraController.getShoulder()
	side = if shoulder < 0 then -1 else 1
	local right = camera.CFrame.RightVector
	local anchor = root.Position + Vector3.new(right.X, 0, right.Z).Unit * SIDE_OFFSET * side + Vector3.new(0, UP_OFFSET, 0)
	local point, onScreen = camera:WorldToViewportPoint(anchor)
	if not onScreen then
		panel.Visible = false
		return
	end
	local target = Vector2.new(point.X + GAP * side, point.Y)
	local previous = screenPosition
	local current: Vector2 = if previous == nil or (previous - target).Magnitude > 400
		then target
		else previous:Lerp(target, 1 - math.exp(-FOLLOW * dt))
	screenPosition = current
	local viewport = camera.ViewportSize
	-- No primeiro frame a janela pode ainda ser menor que o painel: o máximo nunca
	-- fica abaixo do mínimo.
	local minX = 8 + (if side < 0 then WIDTH else 0)
	local minY = 8 + HEIGHT / 2
	local x = math.clamp(current.X, minX, math.max(minX, viewport.X - 8 - (if side > 0 then WIDTH else 0)))
	local y = math.clamp(current.Y, minY, math.max(minY, viewport.Y - 8 - HEIGHT / 2))
	panel.AnchorPoint = Vector2.new(if side > 0 then 0 else 1, 0.5)
	panel.Position = UDim2.fromOffset(x, y)
	panel.Visible = true
end

local function step(dt: number)
	gui.Enabled = not InventoryMenu.isOpen()
	placePanel(dt)

	-- Escudo e vida
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local shield = if character then character:GetAttribute(StatsConfig.ShieldAttribute) else nil
	local maxShield = if character then character:GetAttribute(StatsConfig.MaxShieldAttribute) else nil
	local shieldValue = if typeof(shield) == "number" then shield else 0
	local shieldMax = if typeof(maxShield) == "number" then maxShield else 0
	shieldFill.Size = UDim2.fromScale(if shieldMax > 0 then math.clamp(shieldValue / shieldMax, 0, 1) else 0, 1)
	local health = if humanoid then humanoid.Health else 0
	local maxHealth = if humanoid then humanoid.MaxHealth else 1
	healthFill.Size = UDim2.fromScale(math.clamp(health / math.max(maxHealth, 1), 0, 1), 1)

	-- Munição da arma na mão
	local active = CombatClient.getActiveSlot()
	local weapon = CombatClient.getWeapon()
	if active and weapon then
		local mag, reserve = CombatClient.getAmmo(active)
		magText.Text = tostring(mag)
		magText.TextColor3 = if mag <= math.ceil(weapon.magSize * 0.25) then Ui.Colors.Health else Ui.Colors.Text
		reserveText.Text = if reserve == math.huge then "/∞" else "/" .. tostring(reserve)
	else
		magText.Text = ""
		reserveText.Text = ""
	end
	local progress = CombatClient.getReloadProgress()
	reloadBack.Visible = progress ~= nil
	if progress then
		reloadFill.Size = UDim2.fromScale(progress, 1)
	end

	-- Silhuetas
	for _, slot in WEAPON_SLOTS do
		local card = cards[slot]
		local slotWeapon = CombatClient.getWeaponIn(slot)
		local class = if slotWeapon then slotWeapon.class else nil
		if class ~= card.class and drawSilhouette(card.silhouette, class) then
			card.class = class
		end
		local isActive = slot == active
		for _, block in card.silhouette:GetChildren() do
			if block:IsA("Frame") then
				block.BackgroundColor3 = if isActive then Ui.Colors.Accent else Color3.new(1, 1, 1)
				block.BackgroundTransparency = if isActive then 0 else 0.6
			end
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
	build()
	gui.Parent = player:WaitForChild("PlayerGui")
	-- Depois da câmera, para a HUD não tremer em relação ao personagem
	RunService:BindToRenderStep("TheUnionCombatHud", Enum.RenderPriority.Camera.Value + 4, step)
end

return CombatHud
