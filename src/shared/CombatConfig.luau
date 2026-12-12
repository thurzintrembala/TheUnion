--!strict
-- Teclas, remotes e atributos do combate.

local CombatConfig = {}

CombatConfig.Keys = {
	Fire = { Enum.UserInputType.MouseButton1 :: EnumItem, Enum.KeyCode.ButtonR2 :: EnumItem },
	Reload = { Enum.KeyCode.R :: EnumItem, Enum.KeyCode.ButtonX :: EnumItem },
	Weapon1 = { Enum.KeyCode.One :: EnumItem },
	Weapon2 = { Enum.KeyCode.Two :: EnumItem },
	Weapon3 = { Enum.KeyCode.Three :: EnumItem },
	NextWeapon = { Enum.KeyCode.ButtonY :: EnumItem },
} :: { [string]: { EnumItem } }

CombatConfig.RemotesFolder = "CombatRemotes"
CombatConfig.Remotes = {
	Fire = "Fire", -- cliente -> servidor: disparo e acertos
	Reload = "Reload", -- cliente -> servidor
	Switch = "Switch", -- cliente -> servidor: trocar arma ativa
	HitConfirm = "HitConfirm", -- servidor -> atirador: dano causado
	ShotFx = "ShotFx", -- servidor -> outros clientes: traçantes
} :: { [string]: string }

-- Atributos no Character
CombatConfig.ActiveSlotAttribute = "TU_WeaponSlot" -- "Primary1" | "Primary2" | "Secondary"
CombatConfig.ActiveClassAttribute = "TU_WeaponClass" -- classe da arma na mão

-- Atributo do Player que muda quando o servidor reinicia a munição (renascer, trocar arma
-- no inventário). O cliente então relê TU_Mag_<slot> / TU_Reserve_<slot>.
CombatConfig.AmmoVersionAttribute = "TU_AmmoVersion"
-- Buffs temporários dos efeitos de arma (JSON stat -> valor), publicados no Player.
CombatConfig.BuffsAttribute = "TU_Buffs"

-- Altura de onde os tiros saem, acima do HumanoidRootPart (passa por cima de coberturas
-- baixas, como quem levanta a arma para atirar às cegas).
CombatConfig.MuzzleHeight = 1.5

-- Folga das validações no servidor (latência)
CombatConfig.RateSlack = 0.75 -- aceita disparos até 25% mais rápidos que o rpm
CombatConfig.OriginTolerance = 9 -- distância máxima da origem até o HumanoidRootPart
CombatConfig.HitTolerance = 7 -- distância máxima do ponto de acerto até a parte atingida

-- Caixa de munição (repõe a reserva de todas as armas equipadas)
CombatConfig.AmmoCrate = {
	Tag = "TU_AmmoCrate", -- Part ou Model com esta tag vira uma caixa
	ActionText = "Repor munição",
	ObjectText = "Caixa de munição",
	Key = Enum.KeyCode.E,
	GamepadKey = Enum.KeyCode.ButtonX,
	HoldDuration = 0.5,
	Distance = 8,
	Cooldown = 1,
}

-- Não dá para atirar logo após rolar, transpor ou trocar de arma.
CombatConfig.RollRecovery = 0.1

return CombatConfig
