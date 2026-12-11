--!strict
-- Miras por tipo de arma. A abertura acompanha a dispersão real da arma
-- (CombatClient.getSpread): menos precisão = mira mais aberta.
--   Fuzil:    mira comum sem ponto central e sem o traço de cima (esquerda, direita, baixo)
--   Escopeta: um círculo
--   Pistola:  duas linhas verticais separadas que abrem levemente em cima (um "Y" partido)
-- Fica vermelha quando a mira está sobre um alvo. Esconde a retícula do movimento
-- enquanto houver arma na mão.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InventoryMenu = require(script.Parent:WaitForChild("InventoryMenu"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Crosshair = {}

local NORMAL = Color3.fromRGB(240, 240, 236)
local ON_TARGET = Color3.fromRGB(255, 70, 60)

local gui: ScreenGui
local root: Frame
local styles: { [string]: Frame } = {}
local rifleParts: { left: Frame, right: Frame, bottom: Frame }
local shotgunRing: Frame
local shotgunStroke: UIStroke
local pistolParts: { left: Frame, right: Frame }
local allBars: { Frame } = {}
local shownRadius = 0 -- raio desenhado, suavizado para abrir e fechar sem saltos

local function bar(parent: Instance, size: Vector2, rotation: number?): Frame
	local frame = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = NORMAL,
		Rotation = rotation or 0,
		Parent = parent,
	})
	Ui.stroke(frame, Color3.new(0, 0, 0), 1, 0.55)
	table.insert(allBars, frame)
	return frame
end

local function holder(name: string): Frame
	local frame = Ui.frame({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	})
	styles[name] = frame
	return frame
end

-- Raio em pixels de um cone com meia-abertura `degrees` na câmera atual.
function Crosshair.spreadToPixels(degrees: number): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	local halfFov = math.rad(camera.FieldOfView / 2)
	return math.tan(math.rad(degrees)) / math.tan(halfFov) * (camera.ViewportSize.Y / 2)
end

local function aimingAtTarget(): boolean
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local weapon = CombatClient.getWeapon()
	if not camera or not character or not weapon then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * (weapon.range + 10), params)
	local current: Instance? = if hit then hit.Instance else nil
	while current and current ~= workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
			local humanoid = current:FindFirstChildOfClass("Humanoid") :: Humanoid
			return humanoid.Health > 0 and current:GetAttribute(StatsConfig.MaxShieldAttribute) ~= nil
		end
		current = current.Parent
	end
	return false
end

local function step(dt: number)
	local weapon = CombatClient.getWeapon()
	local visible = weapon ~= nil and not InventoryMenu.isOpen()
	root.Visible = visible
	Hud.setReticleVisible(weapon == nil)
	if not weapon or not visible then
		return
	end

	for name, frame in styles do
		frame.Visible = name == weapon.crosshair
	end

	-- Abre rápido no disparo e acompanha o fechamento da dispersão real
	local wanted = math.max(Crosshair.spreadToPixels(CombatClient.getSpread()), 5)
	local speed = if wanted > shownRadius then 45 else 25
	shownRadius += (wanted - shownRadius) * (1 - math.exp(-speed * dt))
	local radius = shownRadius
	local color = if aimingAtTarget() then ON_TARGET else NORMAL
	local reloading = CombatClient.getReloadProgress() ~= nil
	local transparency = if reloading then 0.65 else 0
	for _, frame in allBars do
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = transparency
	end

	if weapon.crosshair == "Rifle" then
		rifleParts.left.Position = UDim2.fromOffset(-radius - 5, 0)
		rifleParts.right.Position = UDim2.fromOffset(radius + 5, 0)
		rifleParts.bottom.Position = UDim2.fromOffset(0, radius + 5)
	elseif weapon.crosshair == "Shotgun" then
		shotgunRing.Size = UDim2.fromOffset(radius * 2, radius * 2)
		shotgunStroke.Color = color
		shotgunStroke.Transparency = transparency
	elseif weapon.crosshair == "Pistol" then
		local gap = radius * 0.8 + 3
		pistolParts.left.Position = UDim2.fromOffset(-gap, 2)
		pistolParts.right.Position = UDim2.fromOffset(gap, 2)
	end
end

function Crosshair.start()
	gui = Ui.new("ScreenGui", {
		Name = "Crosshair",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
	})
	root = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- Fuzil
	local rifle = holder("Rifle")
	rifleParts = {
		left = bar(rifle, Vector2.new(10, 2)),
		right = bar(rifle, Vector2.new(10, 2)),
		bottom = bar(rifle, Vector2.new(2, 10)),
	}

	-- Escopeta
	local shotgun = holder("Shotgun")
	shotgunRing = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = shotgun,
	})
	Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = shotgunRing })
	shotgunStroke = Ui.stroke(shotgunRing, NORMAL, 2, 0)

	-- Pistola: linhas inclinadas para fora no topo
	local pistol = holder("Pistol")
	pistolParts = {
		left = bar(pistol, Vector2.new(2, 13), -14),
		right = bar(pistol, Vector2.new(2, 13), 14),
	}

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	-- Depois do combate (Camera + 2), para a mira abrir no mesmo quadro do disparo.
	RunService:BindToRenderStep("TheUnionCrosshair", Enum.RenderPriority.Camera.Value + 3, step)
end

-- Raio desenhado da mira (px), para elementos presos a ela.
function Crosshair.getShownRadius(): number
	return shownRadius
end

function Crosshair.getRoot(): Frame
	return root
end

return Crosshair
