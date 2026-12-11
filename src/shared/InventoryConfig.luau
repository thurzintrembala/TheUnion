--!strict
-- Slots de equipamento, teclas do menu e nomes de remotes/atributos do inventário.

local InventoryConfig = {}

export type GearSlot = "Head" | "Chest" | "Backpack" | "Gloves" | "Holster" | "Legs" | "Boots"
export type WeaponSlot = "Primary1" | "Primary2" | "Secondary"

-- Peças vestíveis, na ordem em que aparecem no menu.
InventoryConfig.GearSlots = { "Head", "Chest", "Backpack", "Gloves", "Holster", "Legs", "Boots" } :: { GearSlot }

-- Duas armas principais e uma secundária.
InventoryConfig.WeaponSlots = { "Primary1", "Primary2", "Secondary" } :: { WeaponSlot }

InventoryConfig.SlotNames = {
	Head = "Máscara / Capacete",
	Chest = "Colete",
	Backpack = "Mochila",
	Gloves = "Luvas",
	Holster = "Coldre",
	Legs = "Calças",
	Boots = "Botas",
	Primary1 = "Arma principal 1",
	Primary2 = "Arma principal 2",
	Secondary = "Arma secundária",
} :: { [string]: string }

-- Abre e fecha o menu de inventário. O Roblox Studio consome as teclas I e O durante o
-- play (elas não chegam ao jogo), então B fica como alternativa que funciona em qualquer lugar.
InventoryConfig.ToggleKeys =
	{ Enum.KeyCode.I :: EnumItem, Enum.KeyCode.B :: EnumItem, Enum.KeyCode.ButtonSelect :: EnumItem }

InventoryConfig.RemotesFolder = "InventoryRemotes"
InventoryConfig.ActionRemote = "InventoryAction"

-- Atributo do Player com o estado do inventário em JSON (só leitura no cliente).
InventoryConfig.StateAttribute = "TU_Inventory"

-- Tamanho máximo da mochila (itens não equipados).
InventoryConfig.BackpackCapacity = 30

-- Menu temporário de testes no inventário (gerar armas por modelo e raridade). Sempre
-- ligado no Studio; fora dele só com `DevGiveEverywhere`.
InventoryConfig.DevGiveEverywhere = false

function InventoryConfig.devGiveAllowed(): boolean
	return InventoryConfig.DevGiveEverywhere or game:GetService("RunService"):IsStudio()
end

return InventoryConfig
