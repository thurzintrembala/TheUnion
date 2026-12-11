--!strict
-- Atributos do personagem. A vida é pequena perto do escudo: o escudo é a principal
-- defesa e precisa ser quebrado antes de a vida cair. Cada peça vestível soma atributos
-- (Items.luau, campo `stats`); as armas têm efeitos próprios (WeaponConfig).

local StatsConfig = {}

export type StatKey = "Health" | "Shield" | "CritChance" | "CritDamage" | "HeadshotDamage" | "WeaponDamage"

-- Ordem de exibição
StatsConfig.Keys = { "Shield", "Health", "CritChance", "CritDamage", "HeadshotDamage", "WeaponDamage" } :: { StatKey }

-- Valores do personagem sem nenhum equipamento.
StatsConfig.Base = {
	Health = 2000,
	Shield = 0,
	CritChance = 0.05, -- 5%
	CritDamage = 0.25, -- +25% no crítico
	HeadshotDamage = 0, -- bônus somado ao multiplicador de cabeça da arma
	WeaponDamage = 0, -- +% em todo dano de arma
} :: { [string]: number }

-- Limites de segurança
StatsConfig.MaxCritChance = 0.6

StatsConfig.Names = {
	Health = "Vida",
	Shield = "Escudo",
	CritChance = "Chance de crítico",
	CritDamage = "Dano crítico",
	HeadshotDamage = "Dano na cabeça",
	WeaponDamage = "Dano de arma",
} :: { [string]: string }

-- Quais atributos são percentuais (0.1 = 10%).
StatsConfig.Percent = {
	CritChance = true,
	CritDamage = true,
	HeadshotDamage = true,
	WeaponDamage = true,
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
	return StatsConfig.thousands(value)
end

return StatsConfig
