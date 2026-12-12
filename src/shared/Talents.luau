--!strict
-- Efeitos e mecânicas das armas roxas, laranjas e vermelhas.
--
-- Cada efeito é um ModuleScript em `Shared/TalentDefs` que devolve uma definição (tipo
-- `Talent` abaixo). Arquivos cujo nome começa com "_" são ignorados (ex.: `_Modelo`, o
-- modelo comentado para copiar). Para criar um efeito novo:
--   1. copie `TalentDefs/_Modelo.luau` para `TalentDefs/<Id>.luau` e preencha;
--   2. roxa: `rarity = "Purple"` e ele entra no sorteio de qualquer arma roxa
--      (opcionalmente `classes` limita a tipos de arma); com `target = "Gear"` o efeito é
--      de equipamento e entra no sorteio dos equipamentos roxos;
--      laranja/vermelha: `rarity = "Orange"`/`"Red"` e o modelo de arma em Items.luau
--      aponta para ele com `effect = "<Id>"` (o efeito não entra em sorteio).
--
-- Efeitos de equipamento (`target = "Gear"`) valem sempre que a peça está vestida; no
-- `modify` o primeiro argumento (arma) é nil e `stats` são os atributos da peça.
--
-- O efeito pode agir de dois jeitos, e pode usar os dois:
--   modify   estático: ajusta os números da arma e os stats que ela dá na mão (ex.: +pente,
--            −recarga). Roda em `WeaponRolls.resolve`, então cliente e servidor veem igual.
--   hooks    dinâmico, só no servidor (TalentRuntime): reage a disparo, acerto, abate,
--            recarga e troca de arma; pode mudar o dano de cada acerto, guardar estado por
--            jogador (acúmulos, recargas internas) e dar buffs temporários de stats.

local Shared = script.Parent

export type Context = {
	player: Player,
	slot: string, -- slot da arma ou do equipamento com o efeito
	active: boolean, -- se a arma com o efeito está na mão (equipamento: sempre true)
	weapon: any, -- números finais da arma (WeaponConfig.Weapon resolvido); nil em equipamento
	roll: any, -- rolagem da arma (WeaponRolls.Roll)
	state: { [string]: any }, -- estado livre do efeito para este jogador (zera ao morrer)
	now: number,
	-- Buff temporário de stat (soma no jogador por `duration` segundos). Repetir a mesma
	-- `tag` renova/substitui em vez de acumular.
	addBuff: (key: string, value: number, duration: number, tag: string?) -> (),
}

export type HitInfo = {
	target: Model,
	distance: number,
	headshot: boolean,
	crit: boolean,
	targetShield: number, -- escudo do alvo antes do acerto
}

export type Hooks = {
	-- Antes de processar os projéteis de um disparo.
	onFire: ((ctx: Context) -> ())?,
	-- Multiplicador de dano de um projétil (1 = sem mudança).
	modifyDamage: ((ctx: Context, hit: HitInfo) -> number)?,
	-- Depois de aplicar o dano de um projétil (report = Combat.HitReport).
	onHit: ((ctx: Context, report: any) -> ())?,
	-- O projétil abateu o alvo.
	onKill: ((ctx: Context, report: any) -> ())?,
	-- Recarga concluída (pente cheio) ou cartucho colocado.
	onReload: ((ctx: Context) -> ())?,
	-- A arma entrou / saiu da mão.
	onEquip: ((ctx: Context) -> ())?,
	onUnequip: ((ctx: Context) -> ())?,
}

export type Talent = {
	id: string,
	name: string,
	description: string,
	rarity: "Purple" | "Orange" | "Red",
	-- "Weapon" (padrão) ou "Gear" (equipamento vestível).
	target: ("Weapon" | "Gear")?,
	-- Roxas: tipos de arma que podem receber o efeito (nil = todos).
	classes: { string }?,
	-- Os hooks rodam também com a arma guardada (equipada em outro slot).
	whileHolstered: boolean?,
	-- Peso no sorteio das roxas (padrão 1).
	weight: number?,
	modify: ((weapon: any, stats: { [string]: number }, roll: any, item: any) -> ())?,
	hooks: Hooks?,
}

local Talents = {}

local registry: { [string]: Talent } = {}
local purple: { Talent } = {}

local function register(talent: Talent)
	assert(registry[talent.id] == nil, "Efeito repetido: " .. talent.id)
	registry[talent.id] = talent
	if talent.rarity == "Purple" then
		table.insert(purple, talent)
	end
end

local folder = Shared:FindFirstChild("TalentDefs")
if folder then
	for _, module in folder:GetChildren() do
		if module:IsA("ModuleScript") and string.sub(module.Name, 1, 1) ~= "_" then
			local ok, result = pcall(require, module)
			if ok and typeof(result) == "table" then
				local talent = result :: Talent
				talent.id = talent.id or module.Name
				register(talent)
			else
				warn("[Talents] Falha ao carregar " .. module.Name .. ": " .. tostring(result))
			end
		end
	end
end

function Talents.get(id: string?): Talent?
	return if id then registry[id] else nil
end

function Talents.all(): { [string]: Talent }
	return registry
end

-- Sorteia um efeito de roxa para uma arma da classe `weaponClass` (ou, com
-- `target = "Gear"`, para um equipamento). nil se não houver nenhum.
function Talents.randomPurple(weaponClass: string?, rng: Random, target: string?): string?
	local wanted = target or "Weapon"
	local options: { Talent } = {}
	local total = 0
	for _, talent in purple do
		if (talent.target or "Weapon") ~= wanted then
			continue
		end
		if not talent.classes or (weaponClass and table.find(talent.classes, weaponClass)) then
			table.insert(options, talent)
			total += talent.weight or 1
		end
	end
	if total <= 0 then
		return nil
	end
	local pick = rng:NextNumber() * total
	for _, talent in options do
		pick -= talent.weight or 1
		if pick <= 0 then
			return talent.id
		end
	end
	return options[#options].id
end

return Talents
