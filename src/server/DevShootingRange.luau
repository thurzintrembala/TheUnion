--!strict
-- Campo de tiro de testes (RangeConfig). Criado em tempo de execução, não é salvo no place.
--   - Linha de tiro com coberturas baixas e uma alta (tag Cover), para testar atirar
--     da cobertura e às cegas.
--   - Bonecos-alvo em três distâncias (20, 40 e 65 studs), de quatro tipos com escudo e
--     vida diferentes. Alguns ficam atrás de coberturas baixas (só a cabeça e o peito
--     aparecem).
--   - Placar de TTK: do primeiro acerto até o abate, com as armas usadas.
-- Os bonecos não atiram nem se movem. Sem dano por alguns segundos, voltam a ficar
-- cheios; abatidos, voltam depois de RespawnTime.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Items = require(Shared:WaitForChild("Items"))
local MovementConfig = require(Shared:WaitForChild("MovementConfig"))
local RangeConfig = require(Shared:WaitForChild("RangeConfig"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local AmmoCrate = require(script.Parent:WaitForChild("AmmoCrate"))
local Combat = require(script.Parent:WaitForChild("Combat"))
local Damageable = require(script.Parent:WaitForChild("Damageable"))
local GearVisuals = require(script.Parent:WaitForChild("GearVisuals"))
local StandardCharacter = require(script.Parent:WaitForChild("StandardCharacter"))

type Tier = RangeConfig.Tier

type Spot = {
	tierKey: string,
	cframe: CFrame, -- posição do chão, virado para a linha de tiro
	model: Model?,
	firstHit: number?,
	weapons: { [string]: boolean },
}

local DevShootingRange = {}

local LOW_COLOR = Color3.fromRGB(120, 124, 130)
local HIGH_COLOR = Color3.fromRGB(150, 110, 80)
local LINE_COLOR = Color3.fromRGB(255, 122, 32)

local folder: Folder
local template: Model? = nil
local spots: { Spot } = {}
local byModel: { [Model]: Spot } = {}
local boardLabel: TextLabel? = nil
local boardLines: { string } = {}

local function block(name: string, size: Vector3, cframe: CFrame, color: Color3, isCover: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Concrete
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = folder
	if isCover then
		CollectionService:AddTag(part, MovementConfig.CoverTag)
	end
	return part
end

local function sign(name: string, size: Vector3, cframe: CFrame, text: string, textSize: number): TextLabel
	local board = block(name, size, cframe, Color3.fromRGB(28, 30, 34), false)
	board.Material = Enum.Material.SmoothPlastic
	board.CanQuery = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- virado para +Z (para a linha de tiro)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(236, 236, 232)
	label.TextSize = textSize
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	return label
end

local function findGroundY(at: Vector3): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(Vector3.new(at.X, 200, at.Z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else nil
end

local function updateBoard()
	local label = boardLabel
	if not label then
		return
	end
	local lines = { "TTK (primeiro acerto até o abate)", "" }
	if #boardLines == 0 then
		table.insert(lines, "Atire nos bonecos para medir.")
	end
	for _, line in boardLines do
		table.insert(lines, line)
	end
	label.Text = table.concat(lines, "\n")
end

local function spawnDummy(spot: Spot)
	local base = template
	if not base then
		return
	end
	local tier = RangeConfig.Tiers[spot.tierKey]
	local model = base:Clone()
	model.Name = tier.name

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	root.Anchored = true

	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(spot.cframe * CFrame.new(0, rootHeight, 0))

	model:SetAttribute(RangeConfig.TierAttribute, spot.tierKey)
	model:SetAttribute(RangeConfig.NameAttribute, tier.name)
	humanoid.MaxHealth = tier.health
	humanoid.Health = tier.health
	Damageable.setMax(model, tier.health, tier.shield)
	Damageable.restore(model)

	model.Parent = folder
	if tier.gear then
		local equipped: { [string]: Items.Item } = {}
		for slot, id in Items.StarterLoadout do
			local item = Items.get(id)
			if item and item.kind == "Gear" then
				equipped[slot] = item
			end
		end
		GearVisuals.apply(model, equipped)
	end
	CollectionService:AddTag(model, RangeConfig.TargetTag)

	spot.model = model
	spot.firstHit = nil
	spot.weapons = {}
	byModel[model] = spot

	humanoid.Died:Connect(function()
		byModel[model] = nil
		-- Cai para trás
		model:PivotTo(spot.cframe * CFrame.new(0, 0.6, 1.2) * CFrame.Angles(math.rad(80), 0, 0))
		task.delay(RangeConfig.RespawnTime, function()
			model:Destroy()
			if spot.model == model then
				spot.model = nil
				spawnDummy(spot)
			end
		end)
	end)
end

local function onHit(player: Player, report: Combat.HitReport)
	local spot = byModel[report.target]
	if not spot then
		return
	end
	local now = os.clock()
	if not spot.firstHit then
		spot.firstHit = now
	end
	local character = player.Character
	local class = if character then character:GetAttribute(CombatConfig.ActiveClassAttribute) else nil
	local weapon = WeaponConfig.get(if typeof(class) == "string" then class else nil)
	if weapon then
		spot.weapons[weapon.displayClass] = true
	end

	if report.killed then
		local ttk = now - (spot.firstHit or now)
		local names = {}
		for name in spot.weapons do
			table.insert(names, name)
		end
		table.sort(names)
		local tier = RangeConfig.Tiers[spot.tierKey]
		local line = string.format(
			"%s  ·  %s  ·  %.2f s",
			tier.name,
			if #names > 0 then table.concat(names, " + ") else "?",
			ttk
		)
		print("[Campo de tiro] " .. line)
		report.target:SetAttribute("TU_LastTTK", ttk)
		table.insert(boardLines, 1, line)
		while #boardLines > 10 do
			table.remove(boardLines)
		end
		updateBoard()
	end
end

local function resetIdle()
	local now = os.clock()
	for model, spot in byModel do
		local last = model:GetAttribute("TU_LastDamaged")
		if typeof(last) == "number" and now - last > RangeConfig.ResetAfter and Damageable.isAlive(model) then
			model:SetAttribute("TU_LastDamaged", nil)
			Damageable.restore(model)
			spot.firstHit = nil
			spot.weapons = {}
		end
	end
end

local function build()
	folder = Instance.new("Folder")
	folder.Name = "DevShootingRange"
	folder.Parent = workspace

	local o = RangeConfig.Origin
	local groundY = findGroundY(o + Vector3.new(24, 0, -35))
	if groundY == nil then
		block("Floor", Vector3.new(80, 2, 100), CFrame.new(o.X + 24, -1, o.Z - 40), Color3.fromRGB(70, 74, 70), false)
		groundY = 0
	end
	local y: number = groundY or 0

	local function at(x: number, z: number, height: number): CFrame
		return CFrame.new(o.X + x, y + height / 2, o.Z + z)
	end
	local function ground(x: number, z: number): CFrame
		-- Virado para +Z (para a linha de tiro)
		return CFrame.lookAt(Vector3.new(o.X + x, y, o.Z + z), Vector3.new(o.X + x, y, o.Z + z + 1))
	end

	-- Linha de tiro e coberturas do jogador
	local line = block("FiringLine", Vector3.new(52, 0.1, 0.6), at(24, -2, 0.1), LINE_COLOR, false)
	line.Material = Enum.Material.Neon
	line.CanQuery = false
	block("PlayerCover_A", Vector3.new(8, 3, 1.5), at(6, -7, 3), LOW_COLOR, true)
	block("PlayerCover_B", Vector3.new(8, 3, 1.5), at(20, -7, 3), LOW_COLOR, true)
	block("PlayerCover_High", Vector3.new(6, 8, 1.5), at(32, -7, 8), HIGH_COLOR, true)
	block("PlayerCover_C", Vector3.new(6, 3, 1.5), at(44, -7, 3), LOW_COLOR, true)

	-- Caixa de munição ao lado da linha de tiro
	AmmoCrate.build(ground(-4, 2), folder)

	-- Coberturas do lado dos alvos
	block("TargetCover_A", Vector3.new(5, 3, 1.5), at(6, -37.5, 3), LOW_COLOR, true)
	block("TargetCover_B", Vector3.new(5, 3, 1.5), at(42, -37.5, 3), LOW_COLOR, true)
	block("TargetPillar", Vector3.new(3, 9, 3), at(31, -62, 9), HIGH_COLOR, true)

	-- Placas
	sign("Title", Vector3.new(30, 6, 0.5), at(24, -88, 6) + Vector3.new(0, 6, 0), "CAMPO DE TIRO", 140)
	for _, row in { { z = -20, text = "20" }, { z = -40, text = "40" }, { z = -65, text = "65" } } do
		sign("Distance_" .. row.text, Vector3.new(3, 1.5, 0.3), at(-4, row.z, 1.5), row.text .. " studs", 34)
	end
	boardLabel = sign("TTKBoard", Vector3.new(14, 9, 0.5), at(-12, -4, 9) + Vector3.new(0, 1, 0), "", 30)
	updateBoard()

	-- Bonecos: tipo, x, distância
	local layout = {
		{ tier = "Recruit", x = 4, z = -20 },
		{ tier = "Recruit", x = 14, z = -20 },
		{ tier = "Soldier", x = 24, z = -20 },
		{ tier = "Soldier", x = 34, z = -20 },
		{ tier = "Veteran", x = 44, z = -20 },
		{ tier = "Soldier", x = 6, z = -40 },
		{ tier = "Veteran", x = 18, z = -40 },
		{ tier = "Elite", x = 30, z = -40 },
		{ tier = "Recruit", x = 42, z = -40 },
		{ tier = "Recruit", x = 10, z = -65 },
		{ tier = "Soldier", x = 22, z = -65 },
		{ tier = "Elite", x = 38, z = -65 },
	}
	for _, entry in layout do
		local spot: Spot = {
			tierKey = entry.tier,
			cframe = ground(entry.x, entry.z),
			model = nil,
			firstHit = nil,
			weapons = {},
		}
		table.insert(spots, spot)
	end

	local ok, result = pcall(StandardCharacter.createModel, "Dummy")
	if not ok then
		warn("[Campo de tiro] não foi possível criar o modelo dos bonecos:", result)
		return
	end
	local model = result :: Model
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	template = model

	for _, spot in spots do
		spawnDummy(spot)
	end
end

function DevShootingRange.start()
	local enabled = if RunService:IsStudio() then RangeConfig.EnabledInStudio else RangeConfig.EnabledInLiveGame
	if not enabled then
		return
	end
	Combat.onHit(onHit)
	task.spawn(build)
	task.spawn(function()
		while true do
			task.wait(0.5)
			resetIdle()
		end
	end)
end

return DevShootingRange
