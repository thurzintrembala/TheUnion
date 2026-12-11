--!strict
-- Formato das armas em blocos (Parts simples). Usado para montar o modelo 3D
-- (WeaponVisuals, no servidor) e para desenhar a silhueta no HUD.
-- Coordenadas da arma: -Z = frente (cano), +Y = cima, origem na empunhadura.

export type Block = { size: Vector3, position: Vector3, color: Color3, tilt: number?, material: Enum.Material? }
export type Shape = { blocks: { Block }, muzzle: Vector3 }

local WeaponShapes = {}

-- Escala do modelo 3D em relação aos números abaixo.
WeaponShapes.Scale = 0.62

local METAL = Color3.fromRGB(34, 36, 40)
local POLYMER = Color3.fromRGB(56, 58, 54)
local WOOD = Color3.fromRGB(110, 76, 48)
local ACCENT = Color3.fromRGB(255, 122, 32)

local SHAPES: { [string]: Shape } = {
	AssaultRifle = {
		muzzle = Vector3.new(0, 0.27, -3.0),
		blocks = {
			{ size = Vector3.new(0.34, 0.46, 1.9), position = Vector3.new(0, 0.22, -0.45), color = METAL },
			{ size = Vector3.new(0.3, 0.32, 1.0), position = Vector3.new(0, 0.24, -1.85), color = POLYMER },
			{ size = Vector3.new(0.14, 0.14, 0.8), position = Vector3.new(0, 0.27, -2.6), color = METAL },
			{ size = Vector3.new(0.24, 0.72, 0.34), position = Vector3.new(0, -0.25, -0.75), color = POLYMER, tilt = 12 },
			{ size = Vector3.new(0.22, 0.55, 0.3), position = Vector3.new(0, -0.12, 0.05), color = POLYMER, tilt = -15 },
			{ size = Vector3.new(0.28, 0.42, 1.1), position = Vector3.new(0, 0.12, 0.95), color = POLYMER },
			{ size = Vector3.new(0.16, 0.18, 0.5), position = Vector3.new(0, 0.54, -0.55), color = METAL },
			{
				size = Vector3.new(0.05, 0.05, 0.3),
				position = Vector3.new(0.18, 0.3, -1.6),
				color = ACCENT,
				material = Enum.Material.Neon,
			},
		},
	},
	Shotgun = {
		muzzle = Vector3.new(0, 0.33, -3.25),
		blocks = {
			{ size = Vector3.new(0.38, 0.46, 1.5), position = Vector3.new(0, 0.2, -0.4), color = METAL },
			{ size = Vector3.new(0.2, 0.2, 2.1), position = Vector3.new(0, 0.33, -2.2), color = METAL },
			{ size = Vector3.new(0.18, 0.18, 1.7), position = Vector3.new(0, 0.12, -1.95), color = METAL },
			{ size = Vector3.new(0.3, 0.28, 0.75), position = Vector3.new(0, 0.12, -1.6), color = WOOD },
			{ size = Vector3.new(0.22, 0.55, 0.3), position = Vector3.new(0, -0.12, 0.05), color = WOOD, tilt = -15 },
			{ size = Vector3.new(0.3, 0.5, 1.2), position = Vector3.new(0, 0.06, 1.0), color = WOOD },
		},
	},
	Pistol = {
		muzzle = Vector3.new(0, 0.32, -0.9),
		blocks = {
			{ size = Vector3.new(0.25, 0.28, 1.0), position = Vector3.new(0, 0.32, -0.38), color = METAL },
			{ size = Vector3.new(0.22, 0.65, 0.34), position = Vector3.new(0, -0.05, 0.02), color = POLYMER, tilt = -14 },
			{ size = Vector3.new(0.2, 0.12, 0.55), position = Vector3.new(0, 0.12, -0.45), color = POLYMER },
		},
	},
}

function WeaponShapes.get(class: string): Shape?
	return SHAPES[class]
end

return WeaponShapes
