--!strict
-- Informações sobre os bonecos-alvo (nome, escudo segmentado sobre a vida, valores e TTK).
-- Para não poluir a tela:
--   - só aparecem no alvo sob a mira (some ~0,4 s depois de tirar a mira dele);
--   - enquanto um alvo está na mira, os outros visíveis perto dele na tela aparecem
--     esmaecidos e menores (fora de foco);
--   - alvo atrás de parede não mostra nada; se ele sai da vista, as informações ficam
--     mais transparentes e somem, em no máximo 1 s.
-- Lê só atributos replicados (TU_Shield, TU_MaxShield, Humanoid.Health, TU_LastTTK).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RangeConfig = require(Shared:WaitForChild("RangeConfig"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Fade = { instance: GuiObject, background: number?, text: number?, stroke: number? }

type Bar = {
	model: Model,
	head: BasePart,
	gui: BillboardGui,
	scale: UIScale,
	shieldFill: Frame,
	healthFill: Frame,
	status: TextLabel,
	fades: { Fade },
	alpha: number,
	visible: boolean, -- linha de visão da câmera até ele
	nextCheck: number,
	lastFocus: number,
}

local TargetBars = {}

local SEGMENTS = 5
local LINGER = 0.15 -- segundos que a info fica cheia depois de tirar a mira (some em < 0,8 s)
local NEIGHBOR_RADIUS = 220 -- pixels em volta do alvo focado para mostrar vizinhos
local NEIGHBOR_ALPHA = 0.3
local FADE_IN = 8 -- por segundo
local FADE_OUT = 1.6 -- por segundo (de 1 a 0 em ~0,6 s; sempre menos de 1 s)
local MAX_RANGE = 160

local bars: { [Model]: Bar } = {}
local playerGui: PlayerGui

local function track(fades: { Fade }, instance: GuiObject)
	local entry: Fade = { instance = instance }
	entry.background = instance.BackgroundTransparency
	if instance:IsA("TextLabel") then
		entry.text = instance.TextTransparency
		entry.stroke = instance.TextStrokeTransparency
	end
	table.insert(fades, entry)
end

local function applyAlpha(bar: Bar)
	local a = bar.alpha
	for _, fade in bar.fades do
		local instance = fade.instance
		if fade.background then
			instance.BackgroundTransparency = 1 - (1 - fade.background) * a
		end
		if fade.text and instance:IsA("TextLabel") then
			instance.TextTransparency = 1 - (1 - fade.text) * a
			instance.TextStrokeTransparency = 1 - (1 - (fade.stroke or 1)) * a
		end
	end
	bar.gui.Enabled = a > 0.01
end

local function create(model: Model)
	if bars[model] then
		return
	end
	local head = model:WaitForChild("Head", 5) :: BasePart?
	if not head or not model.Parent then
		return
	end
	local tierKey = model:GetAttribute(RangeConfig.TierAttribute)
	local tier = if typeof(tierKey) == "string" then RangeConfig.Tiers[tierKey] else nil
	local fades: { Fade } = {}

	local gui = Ui.new("BillboardGui", {
		Name = "TargetBar",
		Adornee = head,
		Size = UDim2.fromOffset(120, 34),
		StudsOffsetWorldSpace = Vector3.new(0, 2, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = MAX_RANGE,
		ResetOnSpawn = false,
		Enabled = false,
	})
	local scale = Ui.new("UIScale", { Parent = gui })

	track(
		fades,
		Ui.label({
			Text = Ui.upper(if tier then tier.name else model.Name),
			Font = Ui.FontBold,
			TextSize = 12,
			TextColor3 = if tier then tier.color else Ui.Colors.Text,
			TextStrokeTransparency = 0.5,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 13),
			Parent = gui,
		})
	)

	-- Escudo: barra segmentada
	local shieldBack = Ui.frame({
		Position = UDim2.fromOffset(0, 15),
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = Color3.fromRGB(20, 24, 30),
		BackgroundTransparency = 0.35,
		Parent = gui,
	})
	track(fades, shieldBack)
	local shieldFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Shield,
		Parent = shieldBack,
	})
	track(fades, shieldFill)
	for index = 1, SEGMENTS - 1 do
		track(
			fades,
			Ui.frame({
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(index / SEGMENTS, 0),
				Size = UDim2.new(0, 2, 1, 0),
				BackgroundColor3 = Color3.fromRGB(20, 24, 30),
				ZIndex = 2,
				Parent = shieldBack,
			})
		)
	end

	-- Vida: linha fina embaixo
	local healthBack = Ui.frame({
		Position = UDim2.fromOffset(0, 21),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = Color3.fromRGB(20, 24, 30),
		BackgroundTransparency = 0.35,
		Parent = gui,
	})
	track(fades, healthBack)
	local healthFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Health,
		Parent = healthBack,
	})
	track(fades, healthFill)

	local status = Ui.label({
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 10),
		TextSize = 10,
		TextColor3 = Ui.Colors.Muted,
		TextStrokeTransparency = 0.6,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Parent = gui,
	})
	track(fades, status)

	gui.Parent = playerGui
	local bar: Bar = {
		model = model,
		head = head,
		gui = gui,
		scale = scale,
		shieldFill = shieldFill,
		healthFill = healthFill,
		status = status,
		fades = fades,
		alpha = 0,
		visible = false,
		nextCheck = 0,
		lastFocus = -math.huge,
	}
	bars[model] = bar
	applyAlpha(bar)
end

local function remove(model: Model)
	local bar = bars[model]
	if bar then
		bar.gui:Destroy()
		bars[model] = nil
	end
end

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local character = Players.LocalPlayer.Character
	params.FilterDescendantsInstances = if character then { character } else {}
	return params
end

local function ownerTarget(instance: Instance?): Model?
	local current = instance
	while current and current ~= workspace do
		if current:IsA("Model") and bars[current] then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- Alvo sob a mira (o raio da câmera bate nele antes de qualquer parede).
local function focusedTarget(camera: Camera, params: RaycastParams): Model?
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * (MAX_RANGE + 20), params)
	return if hit then ownerTarget(hit.Instance) else nil
end

-- Linha de visão da câmera até a cabeça e o tronco do alvo.
local function hasLineOfSight(camera: Camera, bar: Bar, params: RaycastParams): boolean
	local origin = camera.CFrame.Position
	local points = { bar.head.Position }
	local torso = bar.model:FindFirstChild("UpperTorso")
	if torso and torso:IsA("BasePart") then
		table.insert(points, torso.Position)
	end
	for _, point in points do
		local offset = point - origin
		if offset.Magnitude > MAX_RANGE then
			return false
		end
		local hit = workspace:Raycast(origin, offset, params)
		if not hit or ownerTarget(hit.Instance) == bar.model then
			return true
		end
	end
	return false
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local params = rayParams()
	local focus = focusedTarget(camera, params)
	local focusScreen: Vector2? = nil
	if focus then
		local focusBar = bars[focus]
		focusBar.lastFocus = now
		focusBar.visible = true
		local point = camera:WorldToViewportPoint(focusBar.head.Position)
		focusScreen = Vector2.new(point.X, point.Y)
	end

	for model, bar in bars do
		if not model.Parent then
			remove(model)
			continue
		end
		if now >= bar.nextCheck and model ~= focus then
			bar.nextCheck = now + 0.1
			bar.visible = hasLineOfSight(camera, bar, params)
		end

		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local dead = humanoid ~= nil and humanoid.Health <= 0

		-- Quanto mostrar
		local wanted = 0
		local focused = model == focus or (now - bar.lastFocus < LINGER)
		if bar.visible and (focused or (dead and now - bar.lastFocus < 3)) then
			wanted = 1
		elseif bar.visible and focusScreen then
			local point, onScreen = camera:WorldToViewportPoint(bar.head.Position)
			if onScreen and (Vector2.new(point.X, point.Y) - focusScreen).Magnitude < NEIGHBOR_RADIUS then
				wanted = NEIGHBOR_ALPHA
			end
		end
		local rate = if wanted > bar.alpha then FADE_IN else FADE_OUT
		if wanted > bar.alpha then
			bar.alpha = math.min(bar.alpha + rate * dt, wanted)
		else
			bar.alpha = math.max(bar.alpha - rate * dt, wanted)
		end
		-- Vizinhos fora de foco ficam menores
		local targetScale = if wanted >= 1 or bar.alpha > NEIGHBOR_ALPHA + 0.05 then 1 else 0.8
		bar.scale.Scale += (targetScale - bar.scale.Scale) * (1 - math.exp(-12 * dt))
		applyAlpha(bar)
		if bar.alpha <= 0.01 then
			continue
		end

		local shield = model:GetAttribute(StatsConfig.ShieldAttribute)
		local maxShield = model:GetAttribute(StatsConfig.MaxShieldAttribute)
		local shieldFraction = if typeof(shield) == "number" and typeof(maxShield) == "number" and maxShield > 0
			then shield / maxShield
			else 0
		local healthFraction = if humanoid and humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0
		bar.shieldFill.Size = UDim2.fromScale(math.clamp(shieldFraction, 0, 1), 1)
		bar.healthFill.Size = UDim2.fromScale(math.clamp(healthFraction, 0, 1), 1)

		if dead then
			local ttk = model:GetAttribute("TU_LastTTK")
			bar.status.Text = if typeof(ttk) == "number" then string.format("ABATIDO · TTK %.2f s", ttk) else "ABATIDO"
			bar.status.TextColor3 = Ui.Colors.Accent
		elseif wanted >= 1 then
			local shieldText = if typeof(shield) == "number" then StatsConfig.thousands(shield) else "0"
			local healthText = if humanoid then StatsConfig.thousands(humanoid.Health) else "0"
			bar.status.Text = shieldText .. "  |  " .. healthText
			bar.status.TextColor3 = Ui.Colors.Muted
		else
			bar.status.Text = ""
		end
	end
end

function TargetBars.start()
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	CollectionService:GetInstanceAddedSignal(RangeConfig.TargetTag):Connect(function(instance)
		if instance:IsA("Model") then
			task.spawn(create, instance)
		end
	end)
	CollectionService:GetInstanceRemovedSignal(RangeConfig.TargetTag):Connect(function(instance)
		if instance:IsA("Model") then
			remove(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(RangeConfig.TargetTag) do
		if instance:IsA("Model") then
			task.spawn(create, instance)
		end
	end
	RunService.RenderStepped:Connect(step)
end

return TargetBars
