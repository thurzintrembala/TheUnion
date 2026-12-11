--!strict
-- Geometria da cobertura: tudo que é raycast para achar, validar e acompanhar coberturas.
-- Uma cobertura é qualquer BasePart com a tag MovementConfig.CoverTag, ou qualquer
-- BasePart dentro de um Model/Folder com essa tag.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))

local CoverCfg = MovementConfig.Cover
local TAG = MovementConfig.CoverTag
local UP = Vector3.yAxis

export type Spot = {
	part: BasePart,
	normal: Vector3, -- horizontal, unitário, saindo da face em direção ao personagem
	facePoint: Vector3, -- ponto na face, na altura da cintura
	position: Vector3, -- onde o HumanoidRootPart deve ficar
	groundY: number,
	low: boolean,
}

export type VaultPlan = {
	land: Vector3, -- posição final do HumanoidRootPart
	topY: number, -- topo da cobertura
	height: number, -- altura do obstáculo acima do chão
	nearFace: Vector3, -- ponto da face de cá (no chão do lado de cá)
	farFace: Vector3, -- ponto da face de lá
}

local CoverQuery = {}

local extraExcluded: { Instance } = {}

function CoverQuery.addExcluded(instance: Instance)
	table.insert(extraExcluded, instance)
end

local function params(): RaycastParams
	local exclude: { Instance } = table.clone(extraExcluded)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = exclude
	p.RespectCanCollide = true
	return p
end

function CoverQuery.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Direção "para a direita" de quem está de frente para a face da cobertura.
function CoverQuery.tangent(normal: Vector3): Vector3
	return UP:Cross(normal)
end

function CoverQuery.isCover(instance: Instance?): boolean
	local current = instance
	while current and current ~= workspace do
		if CollectionService:HasTag(current, TAG) then
			return true
		end
		current = current.Parent
	end
	return false
end

-- Normal horizontal de um acerto, ou nil se a face for inclinada demais (chão, topo).
local function faceNormal(result: RaycastResult): Vector3?
	local flatNormal = CoverQuery.flat(result.Normal)
	if flatNormal.Magnitude < CoverCfg.MinFaceDot then
		return nil
	end
	return flatNormal.Unit
end

function CoverQuery.raycast(origin: Vector3, direction: Vector3): RaycastResult?
	return workspace:Raycast(origin, direction, params())
end

function CoverQuery.groundBelow(position: Vector3, maxDrop: number?): number?
	local hit = workspace:Raycast(position, Vector3.new(0, -(maxDrop or 12), 0), params())
	return if hit then hit.Position.Y else nil
end

-- Raio horizontal contra uma face de cobertura. Retorna o acerto e a normal.
function CoverQuery.probeFace(origin: Vector3, direction: Vector3): (RaycastResult?, Vector3?)
	local hit = workspace:Raycast(origin, direction, params())
	if not hit or not CoverQuery.isCover(hit.Instance) then
		return nil, nil
	end
	local normal = faceNormal(hit)
	if not normal then
		return nil, nil
	end
	return hit, normal
end

-- A cobertura é alta (passa da cabeça) neste ponto?
function CoverQuery.isHigh(position: Vector3, normal: Vector3, groundY: number): boolean
	local origin = Vector3.new(position.X, groundY + CoverCfg.HighCoverHeight, position.Z)
	local hit = workspace:Raycast(origin, -normal * (CoverCfg.Standoff + 1.2), params())
	return hit ~= nil and CoverQuery.isCover(hit.Instance)
end

-- A partir de um ponto perto de uma face e de uma normal aproximada, encontra
-- a posição exata onde o personagem deve ficar encostado.
function CoverQuery.resolveSpot(nearPoint: Vector3, approachNormal: Vector3, rootHeight: number): Spot?
	local n = CoverQuery.flat(approachNormal)
	if n.Magnitude < 0.01 then
		return nil
	end
	n = n.Unit

	local outside = CoverQuery.flat(nearPoint) + n * (CoverCfg.Standoff + 1)
	local groundY = CoverQuery.groundBelow(Vector3.new(outside.X, nearPoint.Y + 4, outside.Z), 20)
	if not groundY then
		return nil
	end
	-- O "chão" encontrado não pode ser o topo de uma cobertura
	local groundHit = workspace:Raycast(Vector3.new(outside.X, groundY + 0.5, outside.Z), Vector3.new(0, -1, 0), params())
	if groundHit and CoverQuery.isCover(groundHit.Instance) then
		return nil
	end

	local waistOrigin = Vector3.new(outside.X, groundY + CoverCfg.WaistHeight, outside.Z)
	local hit, normal = CoverQuery.probeFace(waistOrigin, -n * (CoverCfg.Standoff + 2.5))
	if not hit or not normal then
		return nil
	end

	local position = CoverQuery.flat(hit.Position) + normal * CoverCfg.Standoff + Vector3.new(0, groundY + rootHeight, 0)

	-- Precisa haver espaço para o personagem ficar ali
	local clearance = workspace:Raycast(
		Vector3.new(position.X, groundY + 0.3, position.Z),
		Vector3.new(0, rootHeight + 1.5, 0),
		params()
	)
	if clearance then
		return nil
	end

	return {
		part = hit.Instance :: BasePart,
		normal = normal,
		facePoint = hit.Position,
		position = position,
		groundY = groundY,
		low = not CoverQuery.isHigh(position, normal, groundY),
	}
end

-- Cobertura apontada pelo centro da câmera (para ir de cobertura em cobertura).
-- `skipRadius`: ignora acertos a menos desta distância (no chão) do personagem, como a
-- própria cobertura em que ele está encostado; o raio continua além dela.
function CoverQuery.fromCamera(cameraCFrame: CFrame, rootPosition: Vector3, rootHeight: number, skipRadius: number?): Spot?
	local camToRoot = (rootPosition - cameraCFrame.Position).Magnitude
	local direction = cameraCFrame.LookVector
	local origin = cameraCFrame.Position
	local remaining = CoverCfg.TargetRange + camToRoot
	local hit: RaycastResult? = nil
	for _ = 1, 4 do
		local result = workspace:Raycast(origin, direction * remaining, params())
		if not result then
			return nil
		end
		local near = (CoverQuery.flat(result.Position) - CoverQuery.flat(rootPosition)).Magnitude
		if skipRadius and near < skipRadius then
			local advance = result.Distance + 0.2
			origin += direction * advance
			remaining -= advance
			if remaining <= 0 then
				return nil
			end
		else
			hit = result
			break
		end
	end
	if not hit or not CoverQuery.isCover(hit.Instance) then
		return nil
	end
	if (CoverQuery.flat(hit.Position) - CoverQuery.flat(rootPosition)).Magnitude > CoverCfg.TargetRange then
		return nil
	end
	local approach = faceNormal(hit) or CoverQuery.flat(rootPosition - hit.Position)
	return CoverQuery.resolveSpot(hit.Position, approach, rootHeight)
end

function CoverQuery.pathClear(rootPosition: Vector3, groundY: number, spot: Spot): boolean
	local from = Vector3.new(rootPosition.X, groundY + CoverCfg.WaistHeight, rootPosition.Z)
	local to = Vector3.new(spot.position.X, spot.groundY + CoverCfg.WaistHeight, spot.position.Z)
	local offset = to - from
	if offset.Magnitude < 0.5 then
		return true
	end
	return workspace:Raycast(from, offset, params()) == nil
end

-- Cobertura mais próxima ao redor, preferindo a direção dada (câmera ou movimento).
function CoverQuery.nearby(rootPosition: Vector3, groundY: number, rootHeight: number, preferDir: Vector3): Spot?
	local origin = Vector3.new(rootPosition.X, groundY + CoverCfg.WaistHeight, rootPosition.Z)
	local prefer = if preferDir.Magnitude > 0.01 then CoverQuery.flat(preferDir).Unit else Vector3.zero
	local bestHit: RaycastResult? = nil
	local bestNormal: Vector3? = nil
	local bestScore = math.huge
	local rays = 24
	for i = 0, rays - 1 do
		local angle = (i / rays) * math.pi * 2
		local dir = Vector3.new(math.sin(angle), 0, math.cos(angle))
		local hit, normal = CoverQuery.probeFace(origin, dir * CoverCfg.EnterRange)
		if hit and normal then
			local score = hit.Distance - prefer:Dot(dir) * 2.5
			if score < bestScore then
				bestScore = score
				bestHit = hit
				bestNormal = normal
			end
		end
	end
	if bestHit and bestNormal then
		return CoverQuery.resolveSpot(bestHit.Position, bestNormal, rootHeight)
	end
	return nil
end

-- Contornar uma quina externa: procura a face lateral da cobertura depois da borda.
-- side = +1 (direção da tangente) ou -1.
-- O ponto escolhido fica afastado da quina (no meio da face, se ela for estreita como
-- um muro fino), senão o personagem chega na ponta da face e "cai" da cobertura.
function CoverQuery.aroundCorner(rootPosition: Vector3, normal: Vector3, side: number, groundY: number, rootHeight: number): Spot?
	local outward = CoverQuery.tangent(normal) * side
	local lateral = CoverCfg.EdgeProbe + CoverCfg.Standoff + 0.8
	local base = Vector3.new(rootPosition.X, groundY + CoverCfg.WaistHeight, rootPosition.Z)
	local firstDepth: number? = nil
	local lastDepth = 0
	local firstHit: RaycastResult? = nil
	local firstNormal: Vector3? = nil
	local depth = 0.2
	while depth <= 4 do
		local origin = base + outward * lateral - normal * (CoverCfg.Standoff + depth)
		local hit, faceN = CoverQuery.probeFace(origin, -outward * (lateral + 1))
		local ok = hit ~= nil and faceN ~= nil and faceN:Dot(outward) > 0.7
		if ok then
			if not firstDepth then
				firstDepth = depth
				firstHit = hit
				firstNormal = faceN
			end
			lastDepth = depth
		elseif firstDepth then
			break -- fim da face lateral
		end
		depth += 0.25
	end
	local startDepth = firstDepth
	if not startDepth or not firstHit or not firstNormal then
		return nil
	end
	-- Até 1 stud depois da quina, sem passar do meio da face
	local chosen = math.min(startDepth + 1, (startDepth + lastDepth) / 2)
	local origin = base + outward * lateral - normal * (CoverCfg.Standoff + chosen)
	local hit, faceN = CoverQuery.probeFace(origin, -outward * (lateral + 1))
	if hit and faceN and faceN:Dot(outward) > 0.7 then
		return CoverQuery.resolveSpot(hit.Position, faceN, rootHeight)
	end
	return CoverQuery.resolveSpot(firstHit.Position, firstNormal, rootHeight)
end

-- Canto interno: uma parede de cobertura perpendicular bloqueando o deslize.
function CoverQuery.insideCorner(rootPosition: Vector3, normal: Vector3, side: number, groundY: number, rootHeight: number): Spot?
	local along = CoverQuery.tangent(normal) * side
	local origin = Vector3.new(rootPosition.X, groundY + CoverCfg.WaistHeight, rootPosition.Z)
	local hit, faceN = CoverQuery.probeFace(origin, along * (CoverCfg.Standoff + 0.6))
	if hit and faceN and faceN:Dot(-along) > 0.7 then
		return CoverQuery.resolveSpot(hit.Position, faceN, rootHeight)
	end
	return nil
end

-- Duração da transposição pela altura do obstáculo.
function CoverQuery.vaultDuration(height: number): number
	return if height > CoverCfg.MantleHeight then CoverCfg.MantleDuration else CoverCfg.VaultDuration
end

-- Transpor uma cobertura: mede a espessura e a altura e acha onde aterrissar do outro
-- lado. Vale para muretas baixas e para obstáculos até `VaultMaxHeight` (um pouco mais
-- altos que o personagem).
function CoverQuery.planVault(spot: Spot, rootHeight: number): VaultPlan?
	local n = spot.normal
	local reach = CoverCfg.VaultMaxThickness + 1.5
	local waist = Vector3.new(spot.facePoint.X, spot.groundY + CoverCfg.WaistHeight, spot.facePoint.Z)

	-- Alto demais: a face continua acima da altura máxima
	local above = Vector3.new(waist.X, spot.groundY + CoverCfg.VaultMaxHeight + 0.2, waist.Z) + n * 0.5
	if workspace:Raycast(above, -n * 1.5, params()) then
		return nil
	end

	local backOrigin = waist - n * reach
	local back = workspace:Raycast(backOrigin, n * reach, params())
	if not back then
		return nil
	end
	local thickness = (spot.facePoint - back.Position):Dot(n)
	if thickness <= 0.05 or thickness > CoverCfg.VaultMaxThickness then
		return nil
	end

	local middle = waist - n * (thickness / 2)
	local startY = spot.groundY + CoverCfg.VaultMaxHeight + 1
	local top = workspace:Raycast(
		Vector3.new(middle.X, startY, middle.Z),
		Vector3.new(0, -(CoverCfg.VaultMaxHeight + 1), 0),
		params()
	)
	if not top then
		return nil
	end
	local height = top.Position.Y - spot.groundY
	if height < 0.5 or height > CoverCfg.VaultMaxHeight then
		return nil
	end

	-- Espaço livre em cima do obstáculo para passar o corpo
	if workspace:Raycast(top.Position + Vector3.new(0, 0.1, 0), Vector3.new(0, 3, 0), params()) then
		return nil
	end

	local landFlat = CoverQuery.flat(back.Position) - n * (CoverCfg.Standoff + 0.4)
	local landGround = CoverQuery.groundBelow(Vector3.new(landFlat.X, top.Position.Y + 1, landFlat.Z), 12)
	if not landGround or math.abs(landGround - spot.groundY) > 4 then
		return nil
	end
	local land = landFlat + Vector3.new(0, landGround + rootHeight, 0)

	-- Precisa caber do outro lado
	local blocked = workspace:Raycast(
		Vector3.new(land.X, landGround + 0.3, land.Z),
		Vector3.new(0, rootHeight + 1.5, 0),
		params()
	)
	if blocked then
		return nil
	end

	return {
		land = land,
		topY = top.Position.Y,
		height = height,
		nearFace = Vector3.new(spot.facePoint.X, spot.groundY, spot.facePoint.Z),
		farFace = Vector3.new(back.Position.X, spot.groundY, back.Position.Z),
	}
end

return CoverQuery
