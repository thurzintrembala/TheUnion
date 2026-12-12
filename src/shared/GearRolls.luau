--!strict
-- Rolagens dos equipamentos vestíveis, no mesmo sistema das armas (WeaponRolls.luau):
-- cada peça que o jogador tem é uma cópia única com
--   rarity  raridade (Rarity.luau): mesmo gradiente e mesmos slots de stat das armas
--   damage  aqui é o multiplicador dos atributos base da peça (o "núcleo", ex.: escudo),
--           dentro da mesma faixa de dano da raridade (azul = 90–100% da base)
--   stats   stats sorteados de uma lista própria de equipamento, sem repetir
--   effect  efeito (roxas sorteiam entre os efeitos de equipamento; laranjas/vermelhas
--           do modelo)
--   mods    um único encaixe ("Mod") com uma peça de GearMods
-- Só um equipamento vermelho pode ficar equipado (independente da arma vermelha).
--
-- `resolve` devolve os atributos que a peça soma no personagem.

local Shared = script.Parent
local GearMods = require(Shared:WaitForChild("GearMods"))
local Items = require(Shared:WaitForChild("Items"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Talents = require(Shared:WaitForChild("Talents"))
local WeaponRolls = require(Shared:WaitForChild("WeaponRolls"))

type Item = Items.Item
type Roll = WeaponRolls.Roll
type StatRange = WeaponRolls.StatRange

local GearRolls = {}

-- Stats que podem cair num equipamento (teto na raridade com statScale = 1).
GearRolls.StatPool = {
	{ key = "CritChance", min = 0.03, max = 0.06 },
	{ key = "CritDamage", min = 0.06, max = 0.12 },
	{ key = "HeadshotDamage", min = 0.06, max = 0.12 },
	{ key = "WeaponDamage", min = 0.03, max = 0.06 },
	{ key = "DamageToShield", min = 0.03, max = 0.07 },
	{ key = "DamageToHealth", min = 0.03, max = 0.07 },
	{ key = "Health", min = 200, max = 500 },
	{ key = "ShieldRegen", min = 150, max = 400 },
	{ key = "HealthRegen", min = 20, max = 60 },
} :: { StatRange }

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function GearRolls.roll(item: Item, rarity: string?, rng: Random?): Roll
	local random = rng or Random.new()
	local tier = Rarity.get(rarity or item.rarity or Rarity.random(random))
	local roll: Roll = {
		rarity = tier.id,
		damage = lerp(tier.damage[1], tier.damage[2], random:NextNumber()),
		stats = {},
		effect = item.effect,
	}
	if item.fixedStats then
		for _, range in item.fixedStats do
			table.insert(roll.stats, { key = range.key, value = lerp(range.min, range.max, random:NextNumber()) })
		end
	else
		local pool = table.clone(GearRolls.StatPool)
		for _ = 1, math.min(tier.statSlots, #pool) do
			local range = table.remove(pool, random:NextInteger(1, #pool)) :: StatRange
			table.insert(roll.stats, { key = range.key, value = lerp(range.min, range.max, random:NextNumber()) * tier.statScale })
		end
	end
	if not roll.effect and tier.hasEffect and tier.randomModel then
		roll.effect = Talents.randomPurple(nil, random, "Gear")
	end
	return roll
end

-- Atributos que a peça soma no personagem (núcleo × multiplicador + sorteados + módulo +
-- efeito estático). Sem rolagem, só os atributos base.
local cache: { [Roll]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any

function GearRolls.resolve(item: Item, roll: Roll?): { [string]: number }
	local stats: { [string]: number } = {}
	if not roll then
		for key, value in item.stats or {} do
			stats[key] = value
		end
		return stats
	end
	local cached = cache[roll]
	if cached then
		return cached
	end
	for key, value in item.stats or {} do
		-- Valores inteiros (escudo, vida) ficam inteiros
		local scaled = value * roll.damage
		stats[key] = if value >= 10 then math.floor(scaled + 0.5) else scaled
	end
	for _, stat in roll.stats do
		stats[stat.key] = (stats[stat.key] or 0) + stat.value
	end
	local mod = GearMods.get(roll.mods and roll.mods[GearMods.Slot])
	if mod and GearMods.fits(mod, item.slot) then
		for key, value in mod.stats do
			stats[key] = (stats[key] or 0) + value
		end
	end
	local talent = Talents.get(roll.effect)
	if talent and talent.modify then
		talent.modify(nil, stats, roll, item)
	end
	cache[roll] = stats
	return stats
end

return GearRolls
