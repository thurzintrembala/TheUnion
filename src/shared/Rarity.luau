--!strict
-- Raridades das armas (gradiente): branco, verde, azul, roxo, laranja e vermelho.
--
-- Do branco ao azul a arma melhora nos valores gerais (dano) e ganha um slot de stat a
-- mais. Roxas têm um efeito sorteado entre os efeitos "de roxa" (qualquer modelo); laranjas
-- são modelos específicos com o seu efeito, mais forte; vermelhas são únicas, com stats
-- fixos por modelo (só os valores variam) e uma mecânica própria. Só uma vermelha pode
-- ficar equipada.
--
-- Todos os números de balanceamento ficam aqui; WeaponRolls usa estes valores para sortear.

export type RarityId = "White" | "Green" | "Blue" | "Purple" | "Orange" | "Red"

export type Tier = {
	id: RarityId,
	name: string,
	color: Color3,
	order: number,
	statSlots: number, -- slots de stat sorteados (vermelhas usam a lista fixa do modelo)
	damage: { number }, -- {mínimo, máximo}: multiplicador do dano base da classe
	statScale: number, -- escala dos valores sorteados de cada stat (o teto sobe com a raridade)
	hasEffect: boolean, -- roxa/laranja/vermelha: tem efeito ou mecânica
	randomModel: boolean, -- pode cair em qualquer modelo comum (branco a roxo)
	weight: number, -- peso no sorteio de raridade dos modelos comuns
	unique: boolean?, -- só uma equipada por vez
}

local Rarity = {}

Rarity.Order = { "White", "Green", "Blue", "Purple", "Orange", "Red" } :: { RarityId }

local tiers: { [string]: Tier } = {
	White = {
		id = "White",
		name = "Comum",
		color = Color3.fromRGB(214, 214, 210),
		order = 1,
		statSlots = 0,
		damage = { 0.85 * 0.9, 0.85 },
		statScale = 0.6,
		hasEffect = false,
		randomModel = true,
		weight = 40,
	},
	Green = {
		id = "Green",
		name = "Incomum",
		color = Color3.fromRGB(92, 196, 92),
		order = 2,
		statSlots = 1,
		damage = { 0.92 * 0.9, 0.92 },
		statScale = 0.7,
		hasEffect = false,
		randomModel = true,
		weight = 30,
	},
	Blue = {
		id = "Blue",
		name = "Rara",
		color = Color3.fromRGB(72, 146, 240),
		order = 3,
		statSlots = 2,
		damage = { 1.0 * 0.9, 1.0 },
		statScale = 0.85,
		hasEffect = false,
		randomModel = true,
		weight = 20,
	},
	Purple = {
		id = "Purple",
		name = "Épica",
		color = Color3.fromRGB(170, 96, 232),
		order = 4,
		statSlots = 2,
		damage = { 1.06 * 0.9, 1.06 },
		statScale = 0.92,
		hasEffect = true,
		randomModel = true,
		weight = 10,
	},
	Orange = {
		id = "Orange",
		name = "Lendária",
		color = Color3.fromRGB(240, 140, 40),
		order = 5,
		statSlots = 2,
		damage = { 1.12 * 0.9, 1.12 },
		statScale = 1,
		hasEffect = true,
		randomModel = false,
		weight = 0,
	},
	Red = {
		id = "Red",
		name = "Única",
		color = Color3.fromRGB(226, 52, 52),
		order = 6,
		statSlots = 3,
		damage = { 1.15 * 0.9, 1.15 },
		statScale = 1,
		hasEffect = true,
		randomModel = false,
		weight = 0,
		unique = true,
	},
}

function Rarity.get(id: string?): Tier
	return (if id then tiers[id] else nil) or tiers.White
end

function Rarity.isValid(id: unknown): boolean
	return typeof(id) == "string" and tiers[id :: string] ~= nil
end

-- Sorteia a raridade de um modelo comum (só as que têm `randomModel`), pelos pesos.
function Rarity.random(rng: Random): RarityId
	local total = 0
	for _, id in Rarity.Order do
		local tier = tiers[id]
		if tier.randomModel then
			total += tier.weight
		end
	end
	local pick = rng:NextNumber() * total
	for _, id in Rarity.Order do
		local tier = tiers[id]
		if tier.randomModel then
			pick -= tier.weight
			if pick <= 0 then
				return id
			end
		end
	end
	return "White"
end

return Rarity
