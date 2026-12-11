--!strict
-- Vida e escudo de qualquer modelo que recebe dano (jogadores e bonecos).
--   Escudo: atributos TU_Shield / TU_MaxShield no Model.
--   Vida:   Humanoid.Health / Humanoid.MaxHealth.
-- O dano consome o escudo primeiro; o que sobra passa para a vida.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StatsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StatsConfig"))

local SHIELD = StatsConfig.ShieldAttribute
local MAX_SHIELD = StatsConfig.MaxShieldAttribute

export type Result = {
	shieldDamage: number,
	healthDamage: number,
	shieldBroken: boolean, -- o escudo chegou a zero com este dano
	killed: boolean,
}

local Damageable = {}

function Damageable.getHumanoid(model: Model): Humanoid?
	return model:FindFirstChildOfClass("Humanoid")
end

function Damageable.isAlive(model: Model): boolean
	local humanoid = Damageable.getHumanoid(model)
	return humanoid ~= nil and humanoid.Health > 0
end

-- Ajusta vida e escudo máximos. Mantém a mesma fração atual (equipar um colete com o
-- escudo cheio deixa o escudo cheio).
function Damageable.setMax(model: Model, maxHealth: number, maxShield: number)
	local humanoid = Damageable.getHumanoid(model)
	if humanoid then
		local fraction = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
		humanoid.MaxHealth = maxHealth
		if humanoid.Health > 0 then
			humanoid.Health = math.max(maxHealth * fraction, 1)
		end
	end
	local oldMax = model:GetAttribute(MAX_SHIELD)
	local old = model:GetAttribute(SHIELD)
	local shieldFraction = if typeof(oldMax) == "number" and oldMax > 0 and typeof(old) == "number"
		then old / oldMax
		else 1
	model:SetAttribute(MAX_SHIELD, maxShield)
	model:SetAttribute(SHIELD, maxShield * shieldFraction)
end

-- Enche vida e escudo.
function Damageable.restore(model: Model)
	local humanoid = Damageable.getHumanoid(model)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end
	local maxShield = model:GetAttribute(MAX_SHIELD)
	if typeof(maxShield) == "number" then
		model:SetAttribute(SHIELD, maxShield)
	end
end

function Damageable.getShield(model: Model): (number, number)
	local shield = model:GetAttribute(SHIELD)
	local maxShield = model:GetAttribute(MAX_SHIELD)
	return if typeof(shield) == "number" then shield else 0, if typeof(maxShield) == "number" then maxShield else 0
end

function Damageable.apply(model: Model, amount: number): Result
	local result: Result = { shieldDamage = 0, healthDamage = 0, shieldBroken = false, killed = false }
	local humanoid = Damageable.getHumanoid(model)
	if not humanoid or humanoid.Health <= 0 or amount <= 0 then
		return result
	end

	local shield = Damageable.getShield(model)
	local remaining = amount
	if shield > 0 then
		local absorbed = math.min(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
		result.shieldDamage = absorbed
		result.shieldBroken = shield <= 0
		model:SetAttribute(SHIELD, shield)
	end
	if remaining > 0 then
		local before = humanoid.Health
		humanoid.Health = math.max(before - remaining, 0)
		result.healthDamage = before - humanoid.Health
		result.killed = humanoid.Health <= 0
	end
	model:SetAttribute("TU_LastDamaged", os.clock())
	return result
end

return Damageable
