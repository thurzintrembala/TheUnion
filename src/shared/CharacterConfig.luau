--!strict
-- Aparência padrão de todos os personagens (jogadores e bonecos de treino).
-- O avatar pessoal de cada jogador é ignorado: todo mundo nasce com o mesmo corpo
-- humano R15, sem acessórios, roupas ou pacotes de corpo, para manter a leitura
-- do combate padronizada. As "roupas" são cores de corpo; os equipamentos visíveis
-- (colete, mochila etc.) entram por cima, pelo sistema de equipamentos.

local CharacterConfig = {}

CharacterConfig.Enabled = true

-- Tempo até renascer depois de morrer (segundos).
CharacterConfig.RespawnTime = 4

-- Cores do corpo: pele nas mãos e cabeça, jaqueta escura no tronco e braços,
-- calça cinza-oliva nas pernas.
CharacterConfig.Colors = {
	Head = Color3.fromRGB(204, 142, 105),
	Torso = Color3.fromRGB(52, 60, 72),
	LeftArm = Color3.fromRGB(52, 60, 72),
	RightArm = Color3.fromRGB(52, 60, 72),
	LeftLeg = Color3.fromRGB(78, 80, 68),
	RightLeg = Color3.fromRGB(78, 80, 68),
}

-- Proporções de um adulto comum (valores de HumanoidDescription).
CharacterConfig.Scale = {
	Height = 1,
	Width = 1,
	Depth = 1,
	Head = 1,
	BodyType = 0,
	Proportion = 0,
}

return CharacterConfig
