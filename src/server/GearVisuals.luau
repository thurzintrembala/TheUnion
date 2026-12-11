--!strict
-- Desenha no personagem as peças vestíveis equipadas (máscara, colete, mochila, luvas,
-- coldre, calças/joelheiras, botas), com Parts simples soldadas ao corpo R15.
-- Sem malhas nem texturas externas. As peças não colidem, não têm massa e não entram em
-- raycasts (CanQuery = false), então tiros e coberturas atravessam e acertam o corpo.
--
-- Roda no servidor: as peças replicam para todos. Serve para jogadores e bonecos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Items"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

type Item = Items.Item

type Piece = {
	part: string, -- parte do corpo R15
	size: (Vector3) -> Vector3, -- recebe o tamanho da parte do corpo
	offset: (Vector3) -> CFrame, -- idem, relativo ao centro da parte
	color: Color3,
	material: Enum.Material?,
}

local GearVisuals = {}

local FOLDER = "TU_Gear"

local DARK = Color3.fromRGB(38, 40, 44)
local OLIVE = Color3.fromRGB(86, 90, 66)
local TAN = Color3.fromRGB(150, 128, 92)
local BLACK = Color3.fromRGB(22, 22, 24)
local ORANGE = Color3.fromRGB(255, 122, 32)

-- Peças que envolvem a parte do corpo inteira, um pouco maiores que ela.
local function wrap(part: string, scale: Vector3, color: Color3, material: Enum.Material?): Piece
	return {
		part = part,
		size = function(s)
			return s * scale
		end,
		offset = function()
			return CFrame.identity
		end,
		color = color,
		material = material or Enum.Material.Fabric,
	}
end

local VISUALS: { [string]: { Piece } } = {
	-- Máscara: meia-máscara cobrindo boca e nariz + faixa de óculos
	Head = {
		{
			part = "Head",
			size = function(s)
				return Vector3.new(s.X * 0.86, s.Y * 0.42, 0.22)
			end,
			offset = function(s)
				return CFrame.new(0, -s.Y * 0.2, -s.Z / 2 - 0.05)
			end,
			color = DARK,
			material = Enum.Material.SmoothPlastic,
		},
		{
			part = "Head",
			size = function(s)
				return Vector3.new(s.X * 1.04, s.Y * 0.16, s.Z * 1.04)
			end,
			offset = function(s)
				return CFrame.new(0, s.Y * 0.14, 0)
			end,
			color = BLACK,
			material = Enum.Material.Fabric,
		},
	},
	-- Colete: placa da frente, placa de trás e bolsos
	Chest = {
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.82, s.Y * 0.86, 0.34)
			end,
			offset = function(s)
				return CFrame.new(0, -s.Y * 0.03, -s.Z / 2 - 0.12)
			end,
			color = OLIVE,
			material = Enum.Material.Fabric,
		},
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.82, s.Y * 0.86, 0.28)
			end,
			offset = function(s)
				return CFrame.new(0, -s.Y * 0.03, s.Z / 2 + 0.1)
			end,
			color = OLIVE,
			material = Enum.Material.Fabric,
		},
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.7, s.Y * 0.26, 0.26)
			end,
			offset = function(s)
				return CFrame.new(0, -s.Y * 0.3, -s.Z / 2 - 0.4)
			end,
			color = TAN,
			material = Enum.Material.Fabric,
		},
	},
	-- Mochila: corpo, tampa e uma faixa laranja de identificação
	Backpack = {
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.7, s.Y * 1.05, 0.8)
			end,
			offset = function(s)
				return CFrame.new(0, -s.Y * 0.05, s.Z / 2 + 0.65)
			end,
			color = DARK,
			material = Enum.Material.Fabric,
		},
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.72, s.Y * 0.2, 0.86)
			end,
			offset = function(s)
				return CFrame.new(0, s.Y * 0.42, s.Z / 2 + 0.65)
			end,
			color = OLIVE,
			material = Enum.Material.Fabric,
		},
		{
			part = "UpperTorso",
			size = function(s)
				return Vector3.new(s.X * 0.5, 0.08, 0.05)
			end,
			offset = function(s)
				return CFrame.new(0, s.Y * 0.1, s.Z / 2 + 1.07)
			end,
			color = ORANGE,
			material = Enum.Material.Neon,
		},
	},
	Gloves = {
		wrap("LeftHand", Vector3.new(1.05, 1.08, 1.05), BLACK),
		wrap("RightHand", Vector3.new(1.05, 1.08, 1.05), BLACK),
	},
	-- Coldre na coxa direita
	Holster = {
		{
			part = "RightUpperLeg",
			size = function(s)
				return Vector3.new(0.3, s.Y * 0.7, s.Z * 0.6)
			end,
			offset = function(s)
				return CFrame.new(s.X / 2 + 0.12, -s.Y * 0.05, 0)
			end,
			color = BLACK,
			material = Enum.Material.SmoothPlastic,
		},
	},
	-- Calças: cobrem as pernas, com joelheiras
	Legs = {
		wrap("LeftUpperLeg", Vector3.new(1.06, 1.02, 1.06), OLIVE),
		wrap("RightUpperLeg", Vector3.new(1.06, 1.02, 1.06), OLIVE),
		wrap("LeftLowerLeg", Vector3.new(1.06, 1.02, 1.06), OLIVE),
		wrap("RightLowerLeg", Vector3.new(1.06, 1.02, 1.06), OLIVE),
		{
			part = "LeftLowerLeg",
			size = function(s)
				return Vector3.new(s.X * 0.8, s.Y * 0.32, 0.22)
			end,
			offset = function(s)
				return CFrame.new(0, s.Y * 0.3, -s.Z / 2 - 0.1)
			end,
			color = DARK,
			material = Enum.Material.SmoothPlastic,
		},
		{
			part = "RightLowerLeg",
			size = function(s)
				return Vector3.new(s.X * 0.8, s.Y * 0.32, 0.22)
			end,
			offset = function(s)
				return CFrame.new(0, s.Y * 0.3, -s.Z / 2 - 0.1)
			end,
			color = DARK,
			material = Enum.Material.SmoothPlastic,
		},
	},
	Boots = {
		wrap("LeftFoot", Vector3.new(1.1, 1.3, 1.12), Color3.fromRGB(58, 46, 36), Enum.Material.Leather),
		wrap("RightFoot", Vector3.new(1.1, 1.3, 1.12), Color3.fromRGB(58, 46, 36), Enum.Material.Leather),
	},
}

local function build(model: Model, slot: string, folder: Folder)
	local pieces = VISUALS[slot]
	if not pieces then
		return
	end
	for index, piece in pieces do
		local bodyPart = model:FindFirstChild(piece.part)
		if bodyPart and bodyPart:IsA("BasePart") then
			local part = Instance.new("Part")
			part.Name = string.format("%s_%d", slot, index)
			part.Size = piece.size(bodyPart.Size)
			part.CFrame = bodyPart.CFrame * piece.offset(bodyPart.Size)
			part.Color = piece.color
			part.Material = piece.material or Enum.Material.Fabric
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part.CastShadow = true

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bodyPart
			weld.Part1 = part
			weld.Parent = part
			part.Parent = folder
		end
	end
end

-- Redesenha as peças de `equipped` (slot -> item) no modelo.
function GearVisuals.apply(model: Model, equipped: { [string]: Item })
	local old = model:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	for slot, item in equipped do
		if item.kind == "Gear" then
			build(model, slot, folder)
		end
	end
	folder.Parent = model
end

local function refresh(player: Player)
	local character = player.Character
	if character and character:FindFirstChild("UpperTorso") then
		GearVisuals.apply(character, Inventory.getAllEquipped(player))
	end
end

function GearVisuals.start()
	Inventory.onChanged(refresh)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("UpperTorso", 10)
			-- Espera o corpo terminar de montar (escalas aplicadas) antes de vestir.
			task.wait(0.1)
			if player.Character == character then
				refresh(player)
			end
		end)
		if player.Character then
			task.spawn(refresh, player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return GearVisuals
