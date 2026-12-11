--!strict
-- Valores de ajuste do movimento em terceira pessoa, do rolamento e da cobertura.
-- Tudo que é "sensação" (velocidades, distâncias, câmera) mora aqui para ser ajustado
-- sem mexer na lógica.

local MovementConfig = {}

-- Tag do CollectionService que marca uma cobertura. Pode ir numa Part ou num Model
-- (nesse caso, todas as Parts dentro do Model contam como cobertura).
MovementConfig.CoverTag = "Cover"

-- Nome da pasta de RemoteEvents criada pelo servidor em ReplicatedStorage.
MovementConfig.RemotesFolder = "MovementRemotes"
MovementConfig.StateRemote = "MovementState"
-- Grupo de colisão do corpo enquanto transpõe (não colide com o cenário).
MovementConfig.VaultCollisionGroup = "TU_Vaulting"

-- Atributos replicados no Character para que todos os clientes desenhem a pose.
MovementConfig.Attributes = {
	Pose = "TU_Pose", -- "Default" | "Travel" | "Cover" | "Roll" | "Vault"
	Low = "TU_CoverLow", -- cobertura baixa (agachado)
	Aim = "TU_Aim", -- mirando
	Lean = "TU_Lean", -- -1 esquerda, 0 nada, 1 direita (espiar por um canto)
	RollStart = "TU_RollStart", -- workspace:GetServerTimeNow() do início do rolamento
	VaultStart = "TU_VaultStart", -- workspace:GetServerTimeNow() do início da transposição
	VaultHeight = "TU_VaultHeight", -- altura do obstáculo transposto (studs)
}

MovementConfig.Keys = {
	-- Cada ação aceita KeyCodes e UserInputTypes.
	Forward = { Enum.KeyCode.W },
	Back = { Enum.KeyCode.S },
	Left = { Enum.KeyCode.A },
	Right = { Enum.KeyCode.D },
	Sprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 },
	Cover = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
	Roll = { Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB },
	SwapShoulder = { Enum.KeyCode.Q, Enum.KeyCode.ButtonR3 },
	FreeMouse = { Enum.KeyCode.LeftAlt },
	-- Mira: botão direito do mouse ou gatilho esquerdo (L2)
	Aim = { Enum.UserInputType.MouseButton2 :: EnumItem, Enum.KeyCode.ButtonL2 :: EnumItem },
} :: { [string]: { EnumItem } }

MovementConfig.Movement = {
	WalkSpeed = 12, -- trote padrão
	SprintSpeed = 21,
	AimWalkSpeed = 7,
	CoverRunSpeed = 22, -- correndo para uma cobertura
	CoverMoveSpeed = 8, -- deslizando ao longo da cobertura
	TurnSpeed = 8, -- quão rápido o corpo gira para a direção desejada
	-- Peso: a velocidade não muda na hora, ela acelera e freia (studs/s²). Inverter a
	-- direção precisa frear até parar antes de voltar. Valores menores = mais pesado.
	Acceleration = 36, -- partindo / trocando de direção no trote (0 a 12 em ~0,33 s)
	SprintAcceleration = 16, -- do trote até a corrida (12 a 21 em ~0,55 s)
	Deceleration = 40, -- soltando o direcional (12 a 0 em ~0,3 s)
	CoverAcceleration = 9, -- deslizando na cobertura
	-- Rumo (sem mirar): a direção do movimento gira junto com o corpo, sem deslizar de lado.
	MinTurnRate = math.rad(90), -- giro mínimo (rad/s), para o fim da curva não ficar arrastado
	TurnSlowdown = 0.35, -- fração da velocidade perdida numa curva de 180° (proporcional ao ângulo)
	ReverseAngle = math.rad(135), -- acima disso é "inverter": freia antes de virar
	ReverseSpeed = 2.5, -- abaixo desta velocidade já pode girar no lugar
	AllowJump = false, -- o gênero não usa pulo; a transposição é pela cobertura
}

MovementConfig.Roll = {
	-- Rolamento em mergulho: um salto baixo para a frente, rola no chão e levanta.
	Duration = 0.85,
	Distance = 14,
	Cooldown = 1.15, -- conta a partir do início do rolamento
	DiveEnd = 0.3, -- fração do tempo no ar (mergulho)
	RollEnd = 0.84, -- fração em que termina a cambalhota; o resto é levantar
	DiveLift = 0.7, -- quanto o corpo sobe no mergulho (studs)
}

MovementConfig.Camera = {
	FieldOfView = 70,
	AimFieldOfView = 52,
	SprintFieldOfView = 76,
	MouseSensitivity = 0.0035, -- radianos por pixel
	GamepadSensitivity = 4.0, -- radianos por segundo com o analógico no máximo
	AimSensitivityScale = 0.6,
	MinPitch = math.rad(-65),
	MaxPitch = math.rad(70),

	-- Ponto de órbita, acima do HumanoidRootPart
	PivotHeight = 1.7,
	PivotHeightLowCover = 0.6,

	-- Deslocamento "por cima do ombro" (X = ombro, Y = altura, Z = distância atrás)
	ShoulderOffset = 1.9,
	HeightOffset = 0.35,
	Distance = 7.5,
	AimShoulderOffset = 2.1, -- longe o bastante para a cabeça não tapar a mira
	AimDistance = 4.8,
	CoverDistance = 6.5,

	Smoothing = 14, -- suavização das transições (ombro, zoom, FOV)
	CollisionRadius = 0.45,
}

MovementConfig.Cover = {
	Standoff = 1.35, -- distância do centro do personagem até a face da cobertura
	EnterRange = 6, -- alcance para entrar em uma cobertura próxima
	TargetRange = 32, -- alcance da mira para ir de cobertura em cobertura
	HoldTime = 0.28, -- segurar o botão por este tempo = ir para a cobertura mirada
	MinFaceDot = 0.55, -- quão "vertical" a face precisa ser
	WaistHeight = 1.3, -- altura do raio de detecção, acima do chão
	HighCoverHeight = 4.4, -- se o raio nesta altura bate, a cobertura é alta
	EdgeProbe = 1.1, -- quanto à frente olhar para detectar o fim da cobertura
	ExitHoldTime = 0.3, -- segurar "para trás" por este tempo sai da cobertura
	VaultMaxThickness = 4,
	-- Transpor: muretas baixas num salto apoiado; obstáculos mais altos (até um pouco
	-- acima da cabeça, o personagem tem ~5,2 studs) escalando com as mãos no topo.
	VaultMaxHeight = 6.2,
	MantleHeight = 3.6, -- acima disto, escala em vez de saltar por cima
	VaultDuration = 0.6,
	MantleDuration = 1.1,
	TravelArriveRadius = 0.7,
	CornerStepOut = 1.0,
}

MovementConfig.Pose = {
	-- Agachado na cobertura baixa: agachamento fundo e tronco curvado para a cabeça
	-- ficar abaixo do topo de uma mureta de 3 studs.
	CrouchDrop = 1.55, -- quanto o quadril abaixa
	HipBend = math.rad(92),
	KneeBend = math.rad(-140),
	CrouchHunch = math.rad(40), -- tronco curvado para a frente (junta da cintura)
	CrouchHeadUp = math.rad(26), -- a cabeça compensa parte da curvatura
	AimCrouch = 0.4, -- mirando da cobertura baixa: sobe só o necessário (0 = em pé, 1 = agachado)
	LeanOffset = 1.1, -- deslocamento lateral ao espiar
	LeanTilt = math.rad(14),
	TravelHunch = math.rad(12),
	Smoothing = 12,
}

-- Cria um campo de teste com coberturas quando o place não tem nenhuma Part com a tag.
-- Só roda no Studio.
MovementConfig.DevCourseInStudio = true

return MovementConfig
