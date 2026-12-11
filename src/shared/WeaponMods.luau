--!strict
-- Peças da bancada de modificação. Cada arma tem quatro encaixes (cano, pente, mira e
-- coronha) e cada peça dá um bônus em troca de uma penalidade (ex.: pente estendido:
-- +50% de munição, −20% de velocidade de recarga). Trocar é grátis e só pode ser feito
-- perto de uma bancada. Por enquanto todas as peças estão liberadas.
--
-- Os valores somam nos stats da arma (WeaponRolls.resolve): os stats do personagem
-- (precisão, estabilidade, cadência, recarga, crítico, cabeça) valem com a arma na mão;
-- `MagSize` e `Range` mudam os números da própria arma.

export type ModSlot = "Barrel" | "Magazine" | "Optic" | "Stock"

export type Mod = {
	id: string,
	slot: ModSlot,
	name: string,
	stats: { [string]: number }, -- positivo = bônus, negativo = penalidade
	classes: { string }?, -- tipos de arma que aceitam a peça (nil = todos)
}

local WeaponMods = {}

WeaponMods.Slots = { "Barrel", "Magazine", "Optic", "Stock" } :: { ModSlot }

WeaponMods.SlotNames = {
	Barrel = "Cano",
	Magazine = "Pente",
	Optic = "Mira",
	Stock = "Coronha",
} :: { [string]: string }

-- Bancada no mapa: qualquer Part ou Model com a tag vira uma bancada.
WeaponMods.Bench = {
	Tag = "TU_Workbench",
	PromptName = "TU_WorkbenchPrompt",
	ActionText = "Modificar armas",
	ObjectText = "Bancada",
	Key = Enum.KeyCode.E,
	GamepadKey = Enum.KeyCode.ButtonX,
	HoldDuration = 0.3,
	Distance = 8, -- distância do prompt
	UseDistance = 14, -- o servidor aceita trocas até esta distância de uma bancada
}

local catalog: { [string]: Mod } = {}
local bySlot: { [string]: { Mod } } = {}

local function add(mod: Mod)
	catalog[mod.id] = mod
	bySlot[mod.slot] = bySlot[mod.slot] or {}
	table.insert(bySlot[mod.slot], mod)
end

-- Cano
add({ id = "BRL_Compensator", slot = "Barrel", name = "Compensador", stats = { Stability = 0.15, Accuracy = -0.06 } })
add({ id = "BRL_Long", slot = "Barrel", name = "Cano longo", stats = { Range = 0.25, RateOfFire = -0.05 } })
add({ id = "BRL_Suppressor", slot = "Barrel", name = "Supressor", stats = { HeadshotDamage = 0.1, Range = -0.1 } })

-- Pente
add({ id = "MAG_Extended", slot = "Magazine", name = "Pente estendido", stats = { MagSize = 0.5, ReloadSpeed = -0.2 } })
add({ id = "MAG_Quick", slot = "Magazine", name = "Pente de saque rápido", stats = { ReloadSpeed = 0.25, MagSize = -0.2 } })
add({ id = "MAG_Drum", slot = "Magazine", name = "Tambor", stats = { MagSize = 1, ReloadSpeed = -0.45 } })

-- Mira
add({ id = "OPT_RedDot", slot = "Optic", name = "Ponto vermelho", stats = { Accuracy = 0.08, Stability = -0.04 } })
add({ id = "OPT_Scope", slot = "Optic", name = "Luneta 4x", stats = { HeadshotDamage = 0.15, RateOfFire = -0.08 } })
add({ id = "OPT_Reflex", slot = "Optic", name = "Mira reflexa", stats = { CritChance = 0.04, Accuracy = -0.08 } })

-- Coronha
add({ id = "STK_Tactical", slot = "Stock", name = "Coronha tática", stats = { Stability = 0.12, ReloadSpeed = -0.05 } })
add({ id = "STK_Light", slot = "Stock", name = "Coronha leve", stats = { ReloadSpeed = 0.1, Stability = -0.08 } })
add({ id = "STK_Heavy", slot = "Stock", name = "Coronha pesada", stats = { Accuracy = 0.1, RateOfFire = -0.06 } })

function WeaponMods.get(id: string?): Mod?
	return if id then catalog[id] else nil
end

-- Peças de um encaixe que servem para a classe de arma.
function WeaponMods.options(slot: string, weaponClass: string?): { Mod }
	local result = {}
	for _, mod in bySlot[slot] or {} do
		if not mod.classes or (weaponClass and table.find(mod.classes, weaponClass)) then
			table.insert(result, mod)
		end
	end
	return result
end

-- Diz se a peça pode ir naquele encaixe de uma arma daquela classe.
function WeaponMods.fits(mod: Mod, slot: string, weaponClass: string?): boolean
	return mod.slot == slot and (not mod.classes or (weaponClass ~= nil and table.find(mod.classes, weaponClass) ~= nil))
end

return WeaponMods
