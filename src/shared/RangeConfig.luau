--!strict
-- Campo de tiro de testes: bonecos-alvo parados (não atiram nem andam), coberturas para
-- atirar e um placar de TTK (tempo do primeiro acerto até o abate).
-- Os tipos de boneco têm escudo e vida diferentes, para comparar o TTK das armas.
-- Referência com o fuzil e o conjunto completo, a 20 studs: Recruta ~3 s, Elite ~25 s.

local RangeConfig = {}

-- Cria o campo em tempo de execução no Studio. Não é salvo no place.
RangeConfig.EnabledInStudio = true
RangeConfig.EnabledInLiveGame = false

-- Tag do CollectionService nos bonecos (o cliente desenha as barras sobre eles).
RangeConfig.TargetTag = "TU_Target"

-- Atributos do boneco
RangeConfig.TierAttribute = "TU_TargetTier"
RangeConfig.NameAttribute = "TU_TargetName"

export type Tier = {
	name: string,
	shield: number,
	health: number,
	gear: boolean, -- usa as peças do conjunto (visual)
	color: Color3, -- cor da faixa do nome
}

RangeConfig.Tiers = {
	Recruit = { name = "Recruta", shield = 45000, health = 6000, gear = false, color = Color3.fromRGB(220, 220, 220) },
	Soldier = { name = "Soldado", shield = 110000, health = 12000, gear = false, color = Color3.fromRGB(120, 200, 255) },
	Veteran = { name = "Veterano", shield = 220000, health = 24000, gear = true, color = Color3.fromRGB(190, 120, 255) },
	Elite = { name = "Elite", shield = 400000, health = 40000, gear = true, color = Color3.fromRGB(255, 196, 60) },
} :: { [string]: Tier }

-- Sem levar dano por este tempo, o boneco volta a ficar cheio (segundos).
RangeConfig.ResetAfter = 6
-- Tempo para um boneco abatido voltar.
RangeConfig.RespawnTime = 3

-- Origem do campo (canto da linha de tiro). Fica ao lado do campo de coberturas.
RangeConfig.Origin = Vector3.new(70, 0, -8)

return RangeConfig
