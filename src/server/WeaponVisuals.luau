--!strict
-- Modelos das armas, montados com Parts simples (sem malhas externas). O formato de
-- cada arma está em WeaponShapes (o HUD usa o mesmo desenho para as silhuetas).
-- A arma ativa fica na mão direita; as outras ficam guardadas: principais nas costas,
-- pistola no coldre da coxa. Redesenha ao trocar de arma ou de equipamento.
--
-- Cada modelo tem uma Part "Handle" (invisível, no ponto da empunhadura) e um
-- Attachment "Muzzle" na ponta do cano, de onde saem os traçantes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local WeaponShapes = require(Shared:WaitForChild("WeaponShapes"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

local WeaponVisuals = {}

local FOLDER = "TU_Weapons"
local SCALE = WeaponShapes.Scale

-- Posição da arma ativa em relação à mão direita: o cano aponta para onde os dedos
-- apontam (-Y da mão), em pé.
local GRIP = CFrame.new(0, -0.2, -0.05) * CFrame.Angles(-math.pi / 2, 0, 0)

local function setupPart(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

function WeaponVisuals.build(class: string): Model?
	local shape = WeaponShapes.get(class)
	if not shape then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = class

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	setupPart(handle)
	handle.CFrame = CFrame.identity
	handle.Parent = model
	model.PrimaryPart = handle

	for index, block in shape.blocks do
		local part = Instance.new("Part")
		part.Name = "Block" .. index
		part.Size = block.size * SCALE
		part.Color = block.color
		part.Material = block.material or Enum.Material.SmoothPlastic
		setupPart(part)
		part.CFrame = CFrame.new(block.position * SCALE) * CFrame.Angles(math.rad(block.tilt or 0), 0, 0)
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = part
		weld.C0 = part.CFrame
		weld.Parent = part
		part.Parent = model
	end

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = shape.muzzle * SCALE
	muzzle.Parent = handle
	return model
end

local function attach(model: Model, part: BasePart, offset: CFrame)
	local handle = model.PrimaryPart :: BasePart
	local weld = Instance.new("Weld")
	weld.Name = "Mount"
	weld.Part0 = part
	weld.Part1 = handle
	weld.C0 = offset
	weld.Parent = handle
	model:PivotTo(part.CFrame * offset)
end

local function refresh(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") :: BasePart?
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	local thigh = character:FindFirstChild("RightUpperLeg") :: BasePart?
	if not hand or not torso or not thigh then
		return
	end

	local old = character:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER

	local active = character:GetAttribute(CombatConfig.ActiveSlotAttribute)
	local backIndex = 0
	for _, slot in { "Primary1", "Primary2", "Secondary" } do
		local item = Inventory.getEquipped(player, slot)
		local model = if item and item.weaponClass then WeaponVisuals.build(item.weaponClass) else nil
		if model then
			model.Name = slot
			model.Parent = folder
			if slot == active then
				attach(model, hand, GRIP)
			elseif slot == "Secondary" then
				-- No coldre da coxa direita, apontando para baixo
				attach(
					model,
					thigh,
					CFrame.new(thigh.Size.X / 2 + 0.22, 0.1, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
				)
			else
				-- Nas costas, por cima da mochila, na diagonal
				local side = if backIndex == 0 then 1 else -1
				backIndex += 1
				attach(
					model,
					torso,
					CFrame.new(0, 0, torso.Size.Z / 2 + 1.2)
						* CFrame.Angles(0, 0, math.rad(35 * side))
						* CFrame.Angles(math.pi / 2, 0, 0)
				)
			end
		end
	end
	folder.Parent = character
end

function WeaponVisuals.start()
	Inventory.onChanged(function(player)
		-- Deixa o Combat escolher a arma ativa primeiro
		task.defer(refresh, player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("RightHand", 10)
			character:GetAttributeChangedSignal(CombatConfig.ActiveSlotAttribute):Connect(function()
				refresh(player)
			end)
			task.wait(0.1)
			refresh(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return WeaponVisuals
