--!strict
-- Comportamento de cada classe de arma. Os itens (Items.luau) apontam para uma classe
-- pelo campo `weaponClass`. Ângulos de dispersão em graus (meia-abertura do cone).
--
-- Números pensados para "esponjas de bala": alvos com dezenas de milhares de escudo.
-- Ajuste aqui o TTK.

export type CrosshairStyle = "Rifle" | "Shotgun" | "Pistol"

export type Weapon = {
	class: string,
	displayClass: string,
	crosshair: CrosshairStyle,

	damage: number, -- por projétil
	pellets: number, -- projéteis por disparo (escopeta > 1)
	rpm: number, -- disparos por minuto
	automatic: boolean,

	magSize: number,
	reserve: number, -- munição de reserva inicial (math.huge = infinita)
	reloadTime: number,
	-- Recarga cartucho a cartucho (escopeta de bombeamento): `reloadStart` até o primeiro
	-- cartucho e `shellTime` por cartucho. Atirar interrompe a recarga (se houver munição).
	shellReload: boolean?,
	reloadStart: number?,
	shellTime: number?,
	roundIndicator: boolean?, -- mostra um cartucho por munição acima da mira

	-- Dispersão (graus)
	spreadHip: number, -- sem mirar
	spreadAim: number, -- mirando
	blindFireMultiplier: number, -- atirando da cobertura sem mirar (às cegas)
	moveMultiplier: number, -- andando
	bloomPerShot: number, -- quanto cada disparo abre a mira (graus), fechando logo em seguida
	bloomMax: number,
	bloomRecovery: number, -- velocidade com que a abertura fecha (exponencial, por segundo)

	-- Distância (studs)
	range: number,
	falloffStart: number, -- dano cheio até aqui
	falloffEnd: number, -- dano mínimo a partir daqui
	falloffMin: number, -- fração do dano na distância máxima

	headshotMultiplier: number,
	recoil: number, -- graus de subida da câmera por disparo
	aimFieldOfView: number,
	swapTime: number,
}

local WeaponConfig = {}

local classes: { [string]: Weapon } = {
	AssaultRifle = {
		class = "AssaultRifle",
		displayClass = "Fuzil de assalto",
		crosshair = "Rifle",
		damage = 1500,
		pellets = 1,
		rpm = 650,
		automatic = true,
		magSize = 30,
		reserve = 240,
		reloadTime = 2.2,
		spreadHip = 2.4,
		spreadAim = 0.55,
		blindFireMultiplier = 2.6,
		moveMultiplier = 1.35,
		bloomPerShot = 0.55,
		bloomMax = 1.8,
		bloomRecovery = 9,
		range = 140,
		falloffStart = 35,
		falloffEnd = 75,
		falloffMin = 0.6,
		headshotMultiplier = 1.6,
		recoil = 0.3,
		aimFieldOfView = 50,
		swapTime = 0.45,
	},
	Shotgun = {
		class = "Shotgun",
		displayClass = "Escopeta",
		crosshair = "Shotgun",
		damage = 1150,
		pellets = 9,
		rpm = 75,
		automatic = false,
		magSize = 7,
		reserve = 56,
		reloadTime = 3.0, -- referência; a escopeta recarrega cartucho a cartucho
		shellReload = true,
		reloadStart = 0.3,
		shellTime = 0.48,
		roundIndicator = true,
		spreadHip = 4.5,
		spreadAim = 2.8,
		blindFireMultiplier = 1.8,
		moveMultiplier = 1.15,
		bloomPerShot = 1.4,
		bloomMax = 2.2,
		bloomRecovery = 6,
		range = 45,
		falloffStart = 10,
		falloffEnd = 30,
		falloffMin = 0.15,
		headshotMultiplier = 1.25,
		recoil = 1.1,
		aimFieldOfView = 58,
		swapTime = 0.5,
	},
	Pistol = {
		class = "Pistol",
		displayClass = "Pistola",
		crosshair = "Pistol",
		damage = 2400,
		pellets = 1,
		rpm = 330,
		automatic = false,
		magSize = 12,
		reserve = math.huge,
		reloadTime = 1.5,
		spreadHip = 1.9,
		spreadAim = 0.5,
		blindFireMultiplier = 2.4,
		moveMultiplier = 1.3,
		bloomPerShot = 0.8,
		bloomMax = 2.4,
		bloomRecovery = 7,
		range = 80,
		falloffStart = 20,
		falloffEnd = 45,
		falloffMin = 0.5,
		headshotMultiplier = 1.8,
		recoil = 0.55,
		aimFieldOfView = 54,
		swapTime = 0.3,
	},
}

function WeaponConfig.get(class: string?): Weapon?
	return if class then classes[class] else nil
end

-- Multiplicador de dano pela distância (1 até falloffStart, cai linear até falloffMin).
function WeaponConfig.falloff(weapon: Weapon, distance: number): number
	if distance <= weapon.falloffStart then
		return 1
	end
	if distance >= weapon.falloffEnd then
		return weapon.falloffMin
	end
	local t = (distance - weapon.falloffStart) / (weapon.falloffEnd - weapon.falloffStart)
	return 1 + (weapon.falloffMin - 1) * t
end

return WeaponConfig
