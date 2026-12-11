--!strict
-- Atributos do personagem. A vida é pequena perto do escudo: o escudo é a principal
-- defesa e precisa ser quebrado antes de a vida cair. Cada peça vestível soma atributos
-- (Items.luau, campo `stats`); as armas têm efeitos próprios (WeaponConfig).

local StatsConfig = {}

export type StatKey =
	"Health"
	| "Shield"
	| "HealthRegen"
	| "ShieldRegen"
	| "CritChance"
	| "CritDamage"
	| "HeadshotDamage"
	| "WeaponDamage"
	| "DamageToShield"
	| "DamageToHealth"
	| "RateOfFire"
	| "ReloadSpeed"
	| "Accuracy"
	| "Stability"
	| "MoveSpeed"

-- Ordem de exibição
StatsConfig.Keys = {
	-- Defesa
	"Shield",
	"Health",
	"ShieldRegen",
	"HealthRegen",
	-- Ataque
	"CritChance",
	"CritDamage",
	"HeadshotDamage",
	"WeaponDamage",
	"DamageToShield",
	"DamageToHealth",
	-- Manuseio
	"RateOfFire",
	"ReloadSpeed",
	"Accuracy",
	"Stability",
	-- Movimento
	"MoveSpeed",
} :: { StatKey }

-- Valores do personagem sem nenhum equipamento.
StatsConfig.Base = {
	Health = 2000,
	Shield = 0,
	CritChance = 0.05, -- 5%
	CritDamage = 0.25, -- +25% no crítico
	HeadshotDamage = 0, -- bônus somado ao multiplicador de cabeça da arma
	WeaponDamage = 0, -- +% em todo dano de arma
	HealthRegen = 0, -- vida por segundo (depois de `RegenDelay` sem levar dano)
	ShieldRegen = 0, -- escudo por segundo (depois de `RegenDelay` sem levar dano)
	DamageToShield = 0, -- +% de dano em alvos com escudo
	DamageToHealth = 0, -- +% de dano em alvos sem escudo
	RateOfFire = 0, -- +% de cadência
	ReloadSpeed = 0, -- +% de velocidade de recarga
	Accuracy = 0, -- -% de dispersão
	Stability = 0, -- -% de coice
	MoveSpeed = 0, -- +% de velocidade de movimento
} :: { [string]: number }

-- Limites de segurança (máximo de cada stat depois de somar tudo)
StatsConfig.Max = {
	CritChance = 0.6,
	RateOfFire = 0.6,
	ReloadSpeed = 1,
	Accuracy = 0.7,
	Stability = 0.8,
	MoveSpeed = 0.35,
} :: { [string]: number }
StatsConfig.MaxCritChance = StatsConfig.Max.CritChance

-- Regeneração de vida e escudo só começa depois deste tempo sem levar dano (segundos).
StatsConfig.RegenDelay = 3

StatsConfig.Names = {
	Health = "Vida",
	Shield = "Escudo",
	CritChance = "Chance de crítico",
	CritDamage = "Dano crítico",
	HeadshotDamage = "Dano na cabeça",
	WeaponDamage = "Dano de arma",
	HealthRegen = "Regeneração de vida",
	ShieldRegen = "Regeneração de escudo",
	DamageToShield = "Dano ao escudo",
	DamageToHealth = "Dano à vida",
	RateOfFire = "Cadência",
	ReloadSpeed = "Velocidade de recarga",
	Accuracy = "Precisão",
	Stability = "Estabilidade",
	MoveSpeed = "Velocidade de movimento",
	MagSize = "Capacidade do pente", -- só em armas (WeaponRolls)
	Range = "Alcance", -- só em armas (bancada)
} :: { [string]: string }

-- Quais atributos são percentuais (0.1 = 10%).
StatsConfig.Percent = {
	CritChance = true,
	CritDamage = true,
	HeadshotDamage = true,
	WeaponDamage = true,
	DamageToShield = true,
	DamageToHealth = true,
	RateOfFire = true,
	ReloadSpeed = true,
	Accuracy = true,
	Stability = true,
	MoveSpeed = true,
	MagSize = true,
	Range = true,
} :: { [string]: boolean }

-- Atributos medidos por segundo
StatsConfig.PerSecond = {
	HealthRegen = true,
	ShieldRegen = true,
} :: { [string]: boolean }

-- Atributos do Player com o total de cada stat: "TU_Stat_Shield" etc.
StatsConfig.AttributePrefix = "TU_Stat_"

-- Atributos de escudo em qualquer modelo que recebe dano (jogador ou boneco).
StatsConfig.ShieldAttribute = "TU_Shield"
StatsConfig.MaxShieldAttribute = "TU_MaxShield"

-- Número inteiro com separador de milhar ("33.000").
function StatsConfig.thousands(value: number): string
	local text = tostring(math.floor(value + 0.5))
	local sign = ""
	if string.sub(text, 1, 1) == "-" then
		sign = "-"
		text = string.sub(text, 2)
	end
	local formatted = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1.")))
	if string.sub(formatted, 1, 1) == "." then
		formatted = string.sub(formatted, 2)
	end
	return sign .. formatted
end

function StatsConfig.format(key: string, value: number): string
	if StatsConfig.Percent[key] then
		return string.format("%.1f%%", value * 100)
	end
	if StatsConfig.PerSecond[key] then
		return StatsConfig.thousands(value) .. "/s"
	end
	return StatsConfig.thousands(value)
end

-- Total de um stat do jogador (atributo TU_Stat_* publicado pelo servidor).
function StatsConfig.read(player: Player, key: string): number
	local value = player:GetAttribute(StatsConfig.AttributePrefix .. key)
	return if typeof(value) == "number" then value else (StatsConfig.Base[key] or 0)
end

return StatsConfig
