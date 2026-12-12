--!strict
-- Rolagens das armas. Cada arma que o jogador tem é única: além do modelo (Items.luau)
-- ela guarda uma rolagem sorteada quando caiu:
--   rarity  raridade (Rarity.luau)
--   damage  multiplicador do dano base, dentro da faixa da raridade
--   stats   lista de stats sorteados ({key, value}), um por slot da raridade, sem repetir
--   effect  id do efeito/mecânica (roxa, laranja, vermelha), ou nil
--   mods    peças da bancada (encaixe -> id), ou nil
--
-- `resolve` transforma modelo + rolagem nos números finais da arma (cópia de WeaponConfig
-- com o dano e o pente ajustados) e nos stats que ela dá enquanto está na mão. Cliente e
-- servidor usam a mesma função, então mostram e validam os mesmos números. Outros sistemas
-- (bancada, efeitos) entram com `addModifier`.

local Shared = script.Parent
local Items = require(Shared:WaitForChild("Items"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local StatsConfig = require(Shared:WaitForChild("StatsConfig"))
local Talents = require(Shared:WaitForChild("Talents"))
local WeaponMods = require(Shared:WaitForChild("WeaponMods"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))

type Item = Items.Item
type Weapon = WeaponConfig.Weapon

export type StatRoll = { key: string, value: number }

export type Roll = {
	rarity: string,
	damage: number, -- armas: multiplicador do dano; equipamentos: dos atributos base (GearRolls)
	stats: { StatRoll },
	effect: string?,
	mods: { [string]: string }?,
}

-- Uma entrada da lista de stats possíveis: faixa de valor no teto (statScale = 1).
export type StatRange = { key: string, min: number, max: number }

-- Função que ajusta a arma resolvida (bancada, efeitos). Recebe a cópia da arma e os
-- stats da mão já somados; pode mudar os dois.
export type Modifier = (weapon: Weapon, stats: { [string]: number }, roll: Roll, item: Item) -> ()

local WeaponRolls = {}

-- Stats que podem cair numa arma (um por slot, sem repetir), lista comum a todos os tipos
-- de arma. Os valores são o teto, na raridade com statScale = 1; raridades abaixo
-- multiplicam pela sua escala. Dano e capacidade do pente não entram aqui: são stats
-- globais que toda arma tem (dano rolado pela raridade, pente do modelo + bancada).
WeaponRolls.StatPool = {
	{ key = "CritChance", min = 0.04, max = 0.08 },
	{ key = "CritDamage", min = 0.08, max = 0.16 },
	{ key = "HeadshotDamage", min = 0.1, max = 0.2 },
	{ key = "DamageToShield", min = 0.05, max = 0.1 },
	{ key = "DamageToHealth", min = 0.05, max = 0.1 },
	{ key = "RateOfFire", min = 0.03, max = 0.07 },
	{ key = "ReloadSpeed", min = 0.08, max = 0.16 },
	{ key = "Accuracy", min = 0.06, max = 0.12 },
	{ key = "Stability", min = 0.08, max = 0.16 },
} :: { StatRange }

-- Stats que só existem na arma (não somam no personagem). Vêm da bancada.
WeaponRolls.WeaponOnly = {
	MagSize = true, -- +% de capacidade do pente
	Range = true, -- +% de alcance (alcance máximo e distâncias de queda do dano)
} :: { [string]: boolean }

-- Pisos dos stats somados (penalidades da bancada não podem zerar uma arma).
WeaponRolls.Min = {
	RateOfFire = -0.5,
	ReloadSpeed = -0.6,
	Accuracy = -0.5,
	Stability = -0.5,
	MagSize = -0.6,
	Range = -0.5,
} :: { [string]: number }

local modifiers: { Modifier } = {}

function WeaponRolls.addModifier(modifier: Modifier)
	table.insert(modifiers, modifier)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Sorteia uma rolagem nova para o modelo `item`. Sem `rarity`, usa a raridade fixa do
-- modelo (laranja/vermelha) ou sorteia entre as comuns.
function WeaponRolls.roll(item: Item, rarity: string?, rng: Random?): Roll
	local random = rng or Random.new()
	local tierId = rarity or item.rarity or Rarity.random(random)
	local tier = Rarity.get(tierId)
	local roll: Roll = {
		rarity = tier.id,
		damage = lerp(tier.damage[1], tier.damage[2], random:NextNumber()),
		stats = {},
		effect = item.effect,
	}
	-- Roxas comuns: efeito sorteado entre os efeitos de roxa que servem para a classe.
	if not roll.effect and tier.hasEffect and tier.randomModel then
		roll.effect = Talents.randomPurple(item.weaponClass, random)
	end

	if item.fixedStats then
		-- Vermelhas: sempre os mesmos stats para o mesmo modelo, só o valor varia.
		for _, range in item.fixedStats do
			table.insert(roll.stats, { key = range.key, value = lerp(range.min, range.max, random:NextNumber()) })
		end
	else
		local pool = table.clone(WeaponRolls.StatPool)
		for _ = 1, math.min(tier.statSlots, #pool) do
			local range = table.remove(pool, random:NextInteger(1, #pool)) :: StatRange
			local value = lerp(range.min, range.max, random:NextNumber()) * tier.statScale
			table.insert(roll.stats, { key = range.key, value = value })
		end
	end
	return roll
end

-- Qualidade de um stat sorteado: 0 = mínimo possível, 1 = máximo (na raridade da arma).
function WeaponRolls.quality(item: Item, roll: Roll, stat: StatRoll): number
	local ranges: { StatRange } = item.fixedStats or WeaponRolls.StatPool
	local scale = if item.fixedStats then 1 else Rarity.get(roll.rarity).statScale
	for _, range in ranges do
		if range.key == stat.key then
			local low, high = range.min * scale, range.max * scale
			return if high > low then math.clamp((stat.value - low) / (high - low), 0, 1) else 1
		end
	end
	return 1
end

-- Confere uma rolagem que veio de fora (JSON). Devolve nil se estiver malformada.
function WeaponRolls.sanitize(raw: unknown): Roll?
	if typeof(raw) ~= "table" then
		return nil
	end
	local data = raw :: { [string]: any }
	if not Rarity.isValid(data.rarity) or typeof(data.damage) ~= "number" or typeof(data.stats) ~= "table" then
		return nil
	end
	local stats: { StatRoll } = {}
	for _, entry in data.stats do
		if typeof(entry) == "table" and typeof(entry.key) == "string" and typeof(entry.value) == "number" then
			table.insert(stats, { key = entry.key, value = entry.value })
		end
	end
	local mods: { [string]: string }? = nil
	if typeof(data.mods) == "table" then
		local clean: { [string]: string } = {}
		for slot, id in data.mods do
			if typeof(slot) == "string" and typeof(id) == "string" then
				clean[slot] = id
			end
		end
		mods = clean
	end
	return {
		rarity = data.rarity,
		damage = data.damage,
		stats = stats,
		effect = if typeof(data.effect) == "string" then data.effect else nil,
		mods = mods,
	}
end

-- Números finais da arma e stats que ela dá na mão. O resultado é uma cópia; pode ser
-- guardado (é recalculado só quando a rolagem muda).
local cache: { [Roll]: { weapon: Weapon, stats: { [string]: number } } } = setmetatable({}, { __mode = "k" }) :: any

function WeaponRolls.resolve(item: Item, roll: Roll?): (Weapon?, { [string]: number })
	local base = WeaponConfig.get(item.weaponClass)
	if not base then
		return nil, {}
	end
	if not roll then
		return base, {}
	end
	local cached = cache[roll]
	if cached then
		return cached.weapon, cached.stats
	end

	local weapon = table.clone(base)
	local stats: { [string]: number } = {}
	for _, stat in roll.stats do
		stats[stat.key] = (stats[stat.key] or 0) + stat.value
	end
	weapon.damage = base.damage * roll.damage
	-- Peças da bancada
	if roll.mods then
		for slot, id in roll.mods do
			local mod = WeaponMods.get(id)
			if mod and WeaponMods.fits(mod, slot, item.weaponClass) then
				for key, value in mod.stats do
					stats[key] = (stats[key] or 0) + value
				end
			end
		end
	end
	local talent = Talents.get(roll.effect)
	if talent and talent.modify then
		talent.modify(weapon, stats, roll, item)
	end
	for _, modifier in modifiers do
		modifier(weapon, stats, roll, item)
	end
	-- Stats só da arma
	if stats.MagSize then
		local value = math.max(stats.MagSize, WeaponRolls.Min.MagSize)
		weapon.magSize = math.max(1, math.floor(weapon.magSize * (1 + value) + 0.5))
	end
	if stats.Range then
		local factor = 1 + math.max(stats.Range, WeaponRolls.Min.Range)
		weapon.range *= factor
		weapon.falloffStart *= factor
		weapon.falloffEnd *= factor
	end

	cache[roll] = { weapon = weapon, stats = stats }
	return weapon, stats
end

-- Soma os stats do personagem (`base`) com os da arma na mão, respeitando os limites.
function WeaponRolls.combine(base: { [string]: number }, weaponStats: { [string]: number }): { [string]: number }
	local result = table.clone(base)
	for key, value in weaponStats do
		if not WeaponRolls.WeaponOnly[key] then
			result[key] = (result[key] or 0) + value
		end
	end
	for key, limit in StatsConfig.Max do
		if result[key] then
			result[key] = math.min(result[key], limit)
		end
	end
	for key, limit in WeaponRolls.Min do
		if result[key] then
			result[key] = math.max(result[key], limit)
		end
	end
	return result
end

return WeaponRolls
