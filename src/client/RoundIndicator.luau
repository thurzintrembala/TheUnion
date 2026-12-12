--!strict
-- Indicador de munição em contorno ao redor da mira, para armas com `roundIndicator`
-- (escopeta): uma silhueta de cartucho por munição do pente, dispostas num arco que abraça
-- a parte de cima do círculo da mira, cada uma apontando para fora (como um tambor). Cada
-- disparo apaga um cartucho (fica só o contorno, transparente) e cada cartucho colocado na
-- recarga volta a ser preenchido de cor, com um pequeno "pulo" para fora. O arco acompanha
-- a abertura da mira.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local Crosshair = require(script.Parent:WaitForChild("Crosshair"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Weapon = WeaponConfig.Weapon

type Shell = {
	holder: Frame, -- posição (o "pulo" mexe aqui)
	hull: Frame, -- corpo do cartucho
	base: Frame, -- base de latão
	stroke: UIStroke,
	loaded: boolean,
	pop: number, -- deslocamento para fora do "pulo" (px), decai sozinho
}

local RoundIndicator = {}

local SHELL_SIZE = Vector2.new(5, 13)
local BASE_HEIGHT = 4
local GAP = 3 -- espaço entre cartuchos, medido no arco (px)
local OUTSIDE = 5 -- distância entre a borda da mira e a base dos cartuchos (px)
local MAX_ARC = math.rad(200) -- abertura máxima do arco (mira bem fechada)
local POP = 5 -- tamanho do "pulo" ao entrar um cartucho (px)
local POP_DECAY = 14 -- velocidade com que o pulo volta (por segundo)
local HULL_COLOR = Color3.fromRGB(226, 72, 52) -- casco vermelho
local BASE_COLOR = Color3.fromRGB(222, 176, 82) -- latão
local EMPTY_TRANSPARENCY = 0.88
local FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FILL = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local row: Frame
local shells: { Shell } = {}
local builtFor: Weapon? = nil

local function makeShell(index: number): Shell
	local holder = Ui.frame({
		Name = "Shell" .. index,
		Size = UDim2.fromOffset(SHELL_SIZE.X, SHELL_SIZE.Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = row,
	})
	local hull = Ui.frame({
		Size = UDim2.fromOffset(SHELL_SIZE.X, SHELL_SIZE.Y - BASE_HEIGHT + 1),
		BackgroundColor3 = HULL_COLOR,
		Parent = holder,
	})
	Ui.new("UICorner", { CornerRadius = UDim.new(0, 2), Parent = hull })
	local base = Ui.frame({
		Size = UDim2.fromOffset(SHELL_SIZE.X, BASE_HEIGHT),
		Position = UDim2.fromOffset(0, SHELL_SIZE.Y - BASE_HEIGHT),
		BackgroundColor3 = BASE_COLOR,
		Parent = holder,
	})
	local stroke = Ui.stroke(hull, Color3.fromRGB(240, 240, 236), 1, 1)
	return { holder = holder, hull = hull, base = base, stroke = stroke, loaded = true, pop = 0 }
end

local function build(weapon: Weapon)
	for _, shell in shells do
		shell.holder:Destroy()
	end
	shells = {}
	for i = 1, weapon.magSize do
		table.insert(shells, makeShell(i))
	end
	builtFor = weapon
end

local function setLoaded(shell: Shell, loaded: boolean, animate: boolean)
	if shell.loaded == loaded then
		return
	end
	shell.loaded = loaded
	local fill = if loaded then 0 else EMPTY_TRANSPARENCY
	local outline = if loaded then 1 else 0.35
	if not animate then
		shell.hull.BackgroundTransparency = fill
		shell.base.BackgroundTransparency = fill
		shell.stroke.Transparency = outline
		return
	end
	local info = if loaded then FILL else FADE
	TweenService:Create(shell.hull, info, { BackgroundTransparency = fill }):Play()
	TweenService:Create(shell.base, info, { BackgroundTransparency = fill }):Play()
	TweenService:Create(shell.stroke, info, { Transparency = outline }):Play()
	if loaded then
		shell.pop = POP -- pulo para fora ao entrar o cartucho
	end
end

-- Distribui os cartuchos num arco centrado no topo do círculo da mira. O espaço entre eles
-- é fixo em pixels (medido no arco); se a mira estiver muito fechada, o arco é limitado a
-- `MAX_ARC` e os cartuchos ficam mais juntos.
local function layout(dt: number)
	local count = #shells
	local radius = Crosshair.getShownRadius() + OUTSIDE + SHELL_SIZE.Y / 2
	local stepAngle = (SHELL_SIZE.X + GAP) / radius
	if count > 1 then
		stepAngle = math.min(stepAngle, MAX_ARC / (count - 1))
	end
	local first = -stepAngle * (count - 1) / 2
	for i, shell in shells do
		shell.pop *= math.exp(-POP_DECAY * dt)
		-- Ângulo 0 = topo; positivo = sentido horário (para a direita)
		local angle = first + (i - 1) * stepAngle
		local r = radius + shell.pop
		shell.holder.Position = UDim2.fromOffset(math.sin(angle) * r, -math.cos(angle) * r)
		shell.holder.Rotation = math.deg(angle)
	end
end

local function step(dt: number)
	local weapon = CombatClient.getWeapon()
	local slot = CombatClient.getActiveSlot()
	local show = weapon ~= nil and weapon.roundIndicator == true and slot ~= nil
	row.Visible = show
	if not show or not weapon or not slot then
		return
	end
	local animate = builtFor == weapon
	if builtFor ~= weapon then
		build(weapon)
	end
	local mag = CombatClient.getAmmo(slot)
	for i, shell in shells do
		setLoaded(shell, i <= mag, animate)
	end
	layout(dt)
end

function RoundIndicator.start()
	row = Ui.frame({
		Name = "RoundIndicator",
		Size = UDim2.fromOffset(0, 0),
		Position = UDim2.fromScale(0.5, 0.5), -- centro da mira
		BackgroundTransparency = 1,
		Visible = false,
		Parent = Crosshair.getRoot(),
	})
	-- Depois da mira (Camera + 3)
	RunService:BindToRenderStep("TheUnionRoundIndicator", Enum.RenderPriority.Camera.Value + 4, step)
end

return RoundIndicator
