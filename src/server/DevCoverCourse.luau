--!strict
-- Campo de testes de cobertura, criado em tempo de execução só no Studio e só quando o
-- place ainda não tem nenhuma Part com a tag de cobertura. Não é salvo no place.
-- Quando o mapa de verdade tiver coberturas marcadas, ele deixa de aparecer sozinho.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local AmmoCrate = require(script.Parent:WaitForChild("AmmoCrate"))
local Workbench = require(script.Parent:WaitForChild("Workbench"))

local DevCoverCourse = {}

local LOW_COLOR = Color3.fromRGB(120, 124, 130)
local HIGH_COLOR = Color3.fromRGB(150, 110, 80)

local function findGroundY(): number?
	local hit = workspace:Raycast(Vector3.new(0, 200, -30), Vector3.new(0, -400, 0))
	return if hit then hit.Position.Y else nil
end

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, isCover: boolean)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Concrete
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	if isCover then
		CollectionService:AddTag(part, MovementConfig.CoverTag)
	end
	return part
end

function DevCoverCourse.buildIfNoCover()
	if #CollectionService:GetTagged(MovementConfig.CoverTag) > 0 then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "DevCoverCourse"

	local groundY = findGroundY()
	if groundY == nil then
		block(folder, "Floor", Vector3.new(200, 2, 200), CFrame.new(0, -1, -40), Color3.fromRGB(70, 74, 70), false)
		groundY = 0
	end
	local floorY: number = groundY or 0

	local function at(x: number, z: number, height: number, yaw: number?): CFrame
		return CFrame.new(x, floorY + height / 2, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end

	-- Linha de muretas baixas (agachar, deslizar, transpor, ir de uma para outra)
	block(folder, "LowWall_A", Vector3.new(10, 3, 1.5), at(-12, -20, 3), LOW_COLOR, true)
	block(folder, "LowWall_B", Vector3.new(8, 3, 1.5), at(4, -26, 3), LOW_COLOR, true)
	block(folder, "LowWall_C", Vector3.new(6, 3, 1.5), at(18, -20, 3, 30), LOW_COLOR, true)

	-- Muros altos (ficar de pé, espiar pelas quinas)
	block(folder, "HighWall_A", Vector3.new(10, 8, 1.5), at(-10, -40, 8), HIGH_COLOR, true)
	block(folder, "HighWall_B", Vector3.new(1.5, 8, 10), at(14, -42, 8), HIGH_COLOR, true)

	-- Pilar quadrado (contornar cantos em volta)
	block(folder, "Pillar", Vector3.new(4, 9, 4), at(0, -56, 9), HIGH_COLOR, true)

	-- Bloco baixo e largo como um carro (contornar cantos com cobertura baixa)
	block(folder, "LowBlock", Vector3.new(4.5, 3.4, 9), at(-24, -46, 3.4), LOW_COLOR, true)

	-- Esquina em L, para canto interno e externo
	block(folder, "Corner_L1", Vector3.new(12, 3, 1.5), at(26, -60, 3), LOW_COLOR, true)
	block(folder, "Corner_L2", Vector3.new(1.5, 3, 10), at(31.25, -54.25, 3), LOW_COLOR, true)

	-- Caixa de munição perto do início
	AmmoCrate.build(CFrame.new(-4, floorY, -10), folder)
	-- Bancada de modificação ao lado, de frente para o início
	Workbench.build(CFrame.new(5, floorY, -10) * CFrame.Angles(0, math.pi, 0), folder)

	-- Obstáculos para transpor: médio (escala) e um pouco mais alto que o personagem
	block(folder, "VaultWall_Mid", Vector3.new(8, 4.5, 1.5), at(-36, -20, 4.5), LOW_COLOR, true)
	block(folder, "VaultWall_Tall", Vector3.new(8, 6, 1.5), at(-36, -32, 6), HIGH_COLOR, true)

	folder.Parent = workspace
end

return DevCoverCourse
