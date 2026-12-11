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
}

Items.SetName = "Vigília"

local catalog: { [string]: Item } = {}

local function add(item: Item)
	catalog[item.id] = item
end

-- Equipamentos vestíveis (um por slot)
add({ id = "VIG_Head", name = "Máscara Vigília", kind = "Gear", slot = "Head", set = "Vigília" })
add({ id = "VIG_Chest", name = "Colete Vigília", kind = "Gear", slot = "Chest", set = "Vigília" })
add({ id = "VIG_Backpack", name = "Mochila Vigília", kind = "Gear", slot = "Backpack", set = "Vigília" })
add({ id = "VIG_Gloves", name = "Luvas Vigília", kind = "Gear", slot = "Gloves", set = "Vigília" })
add({ id = "VIG_Holster", name = "Coldre Vigília", kind = "Gear", slot = "Holster", set = "Vigília" })
add({ id = "VIG_Legs", name = "Calças Vigília", kind = "Gear", slot = "Legs", set = "Vigília" })
add({ id = "VIG_Boots", name = "Botas Vigília", kind = "Gear", slot = "Boots", set = "Vigília" })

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
