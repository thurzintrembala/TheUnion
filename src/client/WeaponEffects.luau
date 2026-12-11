--!strict
-- Efeitos visuais locais dos disparos: traçantes, clarão do cano e marca de impacto.
-- Tudo criado no cliente, sem colisão e fora de raycasts.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local WeaponEffects = {}

local folder: Folder? = nil

local function container(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "TU_Effects"
	created.Parent = workspace
	folder = created
	return created
end

local function effectPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	part.Parent = container()
	return part
end

local function fade(part: BasePart, duration: number)
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, duration + 0.05)
end

function WeaponEffects.tracer(from: Vector3, to: Vector3)
	local offset = to - from
	local length = offset.Magnitude
	if length < 0.5 then
		return
	end
	local part = effectPart(
		Vector3.new(0.07, 0.07, length),
		CFrame.lookAt(from + offset / 2, to),
		Color3.fromRGB(255, 226, 160),
		0.25
	)
	fade(part, 0.09)
end

function WeaponEffects.muzzleFlash(position: Vector3, direction: Vector3)
	local part = effectPart(
		Vector3.new(0.35, 0.35, 0.5),
		CFrame.lookAt(position, position + direction),
		Color3.fromRGB(255, 196, 90),
		0.1
	)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 10
	light.Brightness = 3
	light.Parent = part
	fade(part, 0.06)
end

function WeaponEffects.impact(position: Vector3, normal: Vector3?, onTarget: boolean)
	local n = normal or Vector3.yAxis
	local part = effectPart(
		Vector3.new(0.25, 0.25, 0.25),
		CFrame.lookAt(position + n * 0.05, position + n),
		if onTarget then Color3.fromRGB(255, 120, 60) else Color3.fromRGB(210, 205, 190),
		0.2
	)
	fade(part, 0.25)
end

return WeaponEffects
