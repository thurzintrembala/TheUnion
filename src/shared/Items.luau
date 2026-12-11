--!strict
-- Catálogo de itens. Por enquanto existe um único conjunto de equipamentos ("Vigília")
-- e três armas. Cada item tem um id fixo; o inventário guarda instâncias (uid -> id).

local Items = {}

export type ItemKind = "Gear" | "Weapon"
export type WeaponClass = "AssaultRifle" | "Shotgun" | "Pistol"

export type Item = {
	id: string,
	name: string,
	kind: ItemKind,
	-- Gear: o slot onde veste. Weapon: "Primary" (vai em Primary1/Primary2) ou "Secondary".
	slot: string,
	set: string?,
	weaponClass: WeaponClass?,
	description: string?,
	-- Atributos base que a peça soma ao personagem (StatsConfig), na raridade azul a 100%.
	-- Cada cópia multiplica pela sua rolagem e soma stats sorteados (GearRolls.luau).
	-- Armas não têm: os stats delas são sorteados em cada cópia (WeaponRolls.luau).
	stats: { [string]: number }?,
	-- Raridade fixa do modelo (laranjas e vermelhas são modelos próprios). Sem ela, o
	-- modelo é comum e a raridade é sorteada (branco a roxo). Vale para armas e equipamentos.
	rarity: string?,
	-- Laranjas/vermelhas: id do efeito/mecânica do modelo.
	effect: string?,
	-- Vermelhas: stats sempre iguais para o modelo, cada um com a sua faixa de valor.
	fixedStats: { { key: string, min: number, max: number } }?,
}

Items.SetName = "Vigília"

local catalog: { [string]: Item } = {}

local function add(item: Item)
	catalog[item.id] = item
end

-- Equipamentos vestíveis (um por slot). Escudo é o atributo principal de cada peça;
-- vida, crítico e dano entram em quantidades menores.
add({
	id = "VIG_Head",
	name = "Máscara Vigília",
	kind = "Gear",
	slot = "Head",
	set = "Vigília",
	stats = { Shield = 4000, CritChance = 0.06, HeadshotDamage = 0.1 },
})
add({
	id = "VIG_Chest",
	name = "Colete Vigília",
	kind = "Gear",
	slot = "Chest",
	set = "Vigília",
	stats = { Shield = 9000, Health = 500, CritDamage = 0.12 },
})
add({
	id = "VIG_Backpack",
	name = "Mochila Vigília",
	kind = "Gear",
	slot = "Backpack",
	set = "Vigília",
	stats = { Shield = 6000, CritDamage = 0.1 },
})
add({
	id = "VIG_Gloves",
	name = "Luvas Vigília",
	kind = "Gear",
	slot = "Gloves",
	set = "Vigília",
	stats = { Shield = 3000, CritChance = 0.05, WeaponDamage = 0.05 },
})
add({
	id = "VIG_Holster",
	name = "Coldre Vigília",
	kind = "Gear",
	slot = "Holster",
	set = "Vigília",
	stats = { Shield = 3000, Health = 300, CritChance = 0.04 },
})
add({
	id = "VIG_Legs",
	name = "Calças Vigília",
	kind = "Gear",
	slot = "Legs",
	set = "Vigília",
	stats = { Shield = 4500, WeaponDamage = 0.05 },
})
add({
	id = "VIG_Boots",
	name = "Botas Vigília",
	kind = "Gear",
	slot = "Boots",
	set = "Vigília",
	stats = { Shield = 3500, Health = 200, CritDamage = 0.08 },
})

-- Armas
add({
	id = "WPN_AR",
	name = "Fuzil de Assalto R-22",
	kind = "Weapon",
	slot = "Primary",
	weaponClass = "AssaultRifle",
	description = "Automático, equilibrado em qualquer distância.",
})
add({
	id = "WPN_SG",
	name = "Escopeta Bastião",
	kind = "Weapon",
	slot = "Primary",
	weaponClass = "Shotgun",
	description = "Bombeamento, devastadora de perto.",
})
add({
	id = "WPN_PT",
	name = "Pistola M-9",
	kind = "Weapon",
	slot = "Secondary",
	weaponClass = "Pistol",
	description = "Semiautomática, munição infinita na reserva.",
})

-- O que todo jogador recebe ao entrar, já equipado: slot -> id do item.
Items.StarterLoadout = {
	Head = "VIG_Head",
	Chest = "VIG_Chest",
	Backpack = "VIG_Backpack",
	Gloves = "VIG_Gloves",
	Holster = "VIG_Holster",
	Legs = "VIG_Legs",
	Boots = "VIG_Boots",
	Primary1 = "WPN_AR",
	Primary2 = "WPN_SG",
	Secondary = "WPN_PT",
} :: { [string]: string }

-- Raridade das armas e equipamentos iniciais.
Items.StarterRarity = "Blue"

function Items.get(id: string): Item?
	return catalog[id]
end

-- Diz se um item pode ir num slot de equipamento.
function Items.fits(item: Item, slot: string): boolean
	if item.kind == "Gear" then
		return item.slot == slot
	end
	if item.slot == "Primary" then
		return slot == "Primary1" or slot == "Primary2"
	end
	return item.slot == slot
end

return Items
