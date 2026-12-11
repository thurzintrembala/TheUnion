--!strict
-- Todo jogador nasce com o mesmo modelo humano padrão (CharacterConfig), e não com o
-- avatar pessoal. O carregamento automático do Roblox é desligado e este módulo
-- carrega o personagem com uma HumanoidDescription fixa, inclusive ao renascer.
-- Também cria modelos com o mesmo corpo para os bonecos de treino.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterConfig"))

local StandardCharacter = {}

local loading: { [Player]: boolean } = {}

function StandardCharacter.description(): HumanoidDescription
	local d = Instance.new("HumanoidDescription")
	local colors = CharacterConfig.Colors
	d.HeadColor = colors.Head
	d.TorsoColor = colors.Torso
	d.LeftArmColor = colors.LeftArm
	d.RightArmColor = colors.RightArm
	d.LeftLegColor = colors.LeftLeg
	d.RightLegColor = colors.RightLeg

	local scale = CharacterConfig.Scale
	d.HeightScale = scale.Height
	d.WidthScale = scale.Width
	d.DepthScale = scale.Depth
	d.HeadScale = scale.Head
	d.BodyTypeScale = scale.BodyType
	d.ProportionScale = scale.Proportion

	-- Partes de corpo, roupas e acessórios zerados = corpo padrão, sem nada do avatar.
	d.Head = 0
	d.Torso = 0
	d.LeftArm = 0
	d.RightArm = 0
	d.LeftLeg = 0
	d.RightLeg = 0
	d.Shirt = 0
	d.Pants = 0
	d.GraphicTShirt = 0
	return d
end

-- Modelo R15 com o corpo padrão, para bonecos e NPCs.
function StandardCharacter.createModel(name: string): Model
	local model = Players:CreateHumanoidModelFromDescriptionAsync(StandardCharacter.description(), Enum.HumanoidRigType.R15)
	model.Name = name
	return model
end

local function spawnPlayer(player: Player)
	if loading[player] or player.Parent ~= Players then
		return
	end
	loading[player] = true
	local ok, err = pcall(function()
		player:LoadCharacterWithHumanoidDescriptionAsync(StandardCharacter.description())
	end)
	loading[player] = nil
	if not ok then
		warn("[StandardCharacter] falha ao carregar o personagem padrão:", err)
		-- Último recurso: personagem padrão do Roblox, para o jogador não ficar sem corpo.
		pcall(function()
			player:LoadCharacterAsync()
		end)
	end
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		task.delay(CharacterConfig.RespawnTime, function()
			-- Só renasce se ainda for o mesmo personagem (ninguém recarregou antes).
			if player.Parent == Players and player.Character == character then
				spawnPlayer(player)
			end
		end)
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	-- Se já nasceu com o avatar pessoal antes do servidor assumir, é trocado pelo padrão.
	task.spawn(spawnPlayer, player)
end

function StandardCharacter.start()
	if not CharacterConfig.Enabled then
		return
	end
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		loading[player] = nil
	end)
end

return StandardCharacter
