--!strict
-- Peças de bancada dos equipamentos vestíveis: um único encaixe ("Mod") por peça. Como
-- nas armas, cada peça dá um bônus em troca de uma penalidade, e trocar é grátis perto de
-- uma bancada. Os valores somam nos atributos da peça (GearRolls.resolve).

export type GearMod = {
	id: string,
	name: string,
	stats: { [string]: number }, -- positivo = bônus, negativo = penalidade
	slots: { string }?, -- slots de equipamento que aceitam a peça (nil = todos)
}

local GearMods = {}

GearMods.Slot = "Mod"
GearMods.SlotName = "Módulo"

local catalog: { [string]: GearMod } = {}
local ordered: { GearMod } = {}

local function add(mod: GearMod)
	catalog[mod.id] = mod
	table.insert(ordered, mod)
end

add({ id = "GMOD_Plate", name = "Placa extra", stats = { Shield = 2000, MoveSpeed = -0.03 } })
add({ id = "GMOD_Crit", name = "Kit de precisão", stats = { CritChance = 0.04, Shield = -1500 } })
add({ id = "GMOD_Lethal", name = "Munição perfurante", stats = { CritDamage = 0.08, Health = -200 } })
add({ id = "GMOD_Regen", name = "Bateria de escudo", stats = { ShieldRegen = 400, Shield = -1000 } })
add({ id = "GMOD_Medic", name = "Injetor médico", stats = { HealthRegen = 60, WeaponDamage = -0.03 } })
add({ id = "GMOD_Hunter", name = "Óculos de caça", stats = { HeadshotDamage = 0.08, Health = -150 } })

function GearMods.get(id: string?): GearMod?
	return if id then catalog[id] else nil
end

-- Peças que servem num slot de equipamento.
function GearMods.options(gearSlot: string): { GearMod }
	local result = {}
	for _, mod in ordered do
		if not mod.slots or table.find(mod.slots, gearSlot) then
			table.insert(result, mod)
		end
	end
	return result
end

function GearMods.fits(mod: GearMod, gearSlot: string): boolean
	return not mod.slots or table.find(mod.slots, gearSlot) ~= nil
end

return GearMods
