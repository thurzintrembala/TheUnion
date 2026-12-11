--!strict
-- Barras sobre os bonecos-alvo: nome e tipo, escudo (barra segmentada, em cima) e vida
-- (barra vermelha fina, embaixo). Ao abater, mostra o TTK medido pelo servidor.
-- Lê só atributos replicados (TU_Shield, TU_MaxShield, Humanoid.Health, TU_LastTTK).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RangeConfig = require(Shared:WaitForChild("RangeConfig"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Bar = {
	model: Model,
	gui: BillboardGui,
	shieldFill: Frame,
	healthFill: Frame,
	status: TextLabel,
}

local TargetBars = {}

local SEGMENTS = 5
local bars: { [Model]: Bar } = {}
local playerGui: PlayerGui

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

	local gui = Ui.new("BillboardGui", {
		Name = "TargetBar",
		Adornee = head,
		Size = UDim2.fromOffset(150, 46),
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 160,
		ResetOnSpawn = false,
	})

	Ui.label({
		Text = Ui.upper(if tier then tier.name else model.Name),
		Font = Ui.FontBold,
		TextSize = 14,
		TextColor3 = if tier then tier.color else Ui.Colors.Text,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 16),
		Parent = gui,
	})

	-- Escudo: barra segmentada
	local shieldBack = Ui.frame({
		Position = UDim2.fromOffset(0, 19),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = Color3.fromRGB(20, 24, 30),
		BackgroundTransparency = 0.3,
		Parent = gui,
	})
	local shieldFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Shield,
		Parent = shieldBack,
	})
	for index = 1, SEGMENTS - 1 do
		Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(index / SEGMENTS, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundColor3 = Color3.fromRGB(20, 24, 30),
			ZIndex = 2,
			Parent = shieldBack,
		})
	end

	-- Vida: barra fina embaixo
	local healthBack = Ui.frame({
		Position = UDim2.fromOffset(0, 29),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = Color3.fromRGB(20, 24, 30),
		BackgroundTransparency = 0.3,
		Parent = gui,
	})
	local healthFill = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.Colors.Health,
		Parent = healthBack,
	})

	local status = Ui.label({
		Position = UDim2.fromOffset(0, 33),
		Size = UDim2.new(1, 0, 0, 13),
		TextSize = 11,
		TextColor3 = Ui.Colors.Muted,
		TextStrokeTransparency = 0.6,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Parent = gui,
	})

	gui.Parent = playerGui
	bars[model] = {
		model = model,
		gui = gui,
		shieldFill = shieldFill,
		healthFill = healthFill,
		status = status,
	}
end

local function remove(model: Model)
	local bar = bars[model]
	if bar then
		bar.gui:Destroy()
		bars[model] = nil
	end
end

local function step()
	for model, bar in bars do
		if not model.Parent then
			remove(model)
			continue
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local shield = model:GetAttribute(StatsConfig.ShieldAttribute)
		local maxShield = model:GetAttribute(StatsConfig.MaxShieldAttribute)
		local shieldFraction = if typeof(shield) == "number" and typeof(maxShield) == "number" and maxShield > 0
			then shield / maxShield
			else 0
		local healthFraction = if humanoid and humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0
		bar.shieldFill.Size = UDim2.fromScale(math.clamp(shieldFraction, 0, 1), 1)
		bar.healthFill.Size = UDim2.fromScale(math.clamp(healthFraction, 0, 1), 1)

		if humanoid and humanoid.Health <= 0 then
			local ttk = model:GetAttribute("TU_LastTTK")
			bar.status.Text = if typeof(ttk) == "number" then string.format("ABATIDO · TTK %.2f s", ttk) else "ABATIDO"
			bar.status.TextColor3 = Ui.Colors.Accent
		else
			local shieldText = if typeof(shield) == "number" then StatsConfig.thousands(shield) else "0"
			local healthText = if humanoid then StatsConfig.thousands(humanoid.Health) else "0"
			bar.status.Text = shieldText .. "  |  " .. healthText
			bar.status.TextColor3 = Ui.Colors.Muted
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
