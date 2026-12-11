--!strict
-- Caixas de munição: qualquer Part ou Model com a tag `CombatConfig.AmmoCrate.Tag` ganha
-- um ProximityPrompt que repõe o estoque (reserva) de todas as armas equipadas. O pente
-- não muda: o jogador recarrega normalmente depois.
--
-- Caixas podem ser colocadas no mapa à mão (basta a tag) ou criadas com `AmmoCrate.build`
-- (os campos de teste usam). Uso ilimitado, com um intervalo curto por jogador.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig"))
local Combat = require(script.Parent:WaitForChild("Combat"))

local CrateCfg = CombatConfig.AmmoCrate

local AmmoCrate = {}

local lastUse: { [Player]: number } = {}

local BODY_COLOR = Color3.fromRGB(62, 70, 48)
local LID_COLOR = Color3.fromRGB(52, 58, 40)
local BAND_COLOR = Color3.fromRGB(230, 170, 40)
local BRASS = Color3.fromRGB(205, 160, 70)

local function promptParent(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function attach(instance: Instance)
	local part = promptParent(instance)
	if not part or part:FindFirstChild("TU_AmmoPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TU_AmmoPrompt"
	prompt.ActionText = CrateCfg.ActionText
	prompt.ObjectText = CrateCfg.ObjectText
	prompt.KeyboardKeyCode = CrateCfg.Key
	prompt.GamepadKeyCode = CrateCfg.GamepadKey
	prompt.HoldDuration = CrateCfg.HoldDuration
	prompt.MaxActivationDistance = CrateCfg.Distance
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player: Player)
		local now = os.clock()
		if now - (lastUse[player] or -math.huge) < CrateCfg.Cooldown then
			return
		end
		lastUse[player] = now
		Combat.refillReserve(player)
	end)
end

-- Monta uma caixa de munição simples (Parts) com a frente virada para `cframe.LookVector`.
-- `cframe` é o centro da base, no chão.
function AmmoCrate.build(cframe: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "AmmoCrate"

	local function part(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cframe * offset
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local body = part("Body", Vector3.new(3.2, 1.6, 1.8), CFrame.new(0, 0.8, 0), BODY_COLOR)
	part("Lid", Vector3.new(3.3, 0.25, 1.9), CFrame.new(0, 1.72, 0), LID_COLOR)
	part("Band", Vector3.new(3.24, 0.3, 1.84), CFrame.new(0, 1.1, 0), BAND_COLOR, Enum.Material.SmoothPlastic)
	for i, x in { -0.9, 0.9 } do
		part("Handle" .. i, Vector3.new(0.5, 0.15, 0.15), CFrame.new(x, 1.2, -0.98), LID_COLOR)
	end
	-- Alguns cartuchos sobre a tampa
	for i = 1, 4 do
		local shell = part(
			"Round" .. i,
			Vector3.new(0.18, 0.55, 0.18),
			CFrame.new(-0.6 + i * 0.24, 2.12, 0.2) * CFrame.Angles(0, 0, math.rad(90)),
			BRASS,
			Enum.Material.SmoothPlastic
		)
		shell.CanCollide = false
		shell.CanQuery = false
	end
	model.PrimaryPart = body
	CollectionService:AddTag(model, CrateCfg.Tag)
	model.Parent = parent
	return model
end

function AmmoCrate.start()
	CollectionService:GetInstanceAddedSignal(CrateCfg.Tag):Connect(attach)
	for _, instance in CollectionService:GetTagged(CrateCfg.Tag) do
		attach(instance)
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return AmmoCrate
