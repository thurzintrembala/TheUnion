--!strict
-- Indicador de munição acima da mira, para armas com `roundIndicator` (escopeta): uma
-- silhueta de cartucho por munição do pente. Cada disparo apaga um cartucho (fica só o
-- contorno, transparente) e cada cartucho colocado na recarga volta a ser preenchido de
-- cor, com um pequeno "pulo". Acompanha a abertura da mira (fica logo acima dela).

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
}

local RoundIndicator = {}

local SHELL_SIZE = Vector2.new(5, 13)
local BASE_HEIGHT = 4
local GAP = 3
local ABOVE = 12 -- distância acima da borda da mira (px)
local HULL_COLOR = Color3.fromRGB(226, 72, 52) -- casco vermelho
local BASE_COLOR = Color3.fromRGB(222, 176, 82) -- latão
local EMPTY_TRANSPARENCY = 0.88
local FADE = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FILL = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local row: Frame
local shells: { Shell } = {}
local builtFor: Weapon? = nil

local function makeShell(index: number, count: number): Shell
	local width = count * SHELL_SIZE.X + (count - 1) * GAP
	local x = -width / 2 + (index - 1) * (SHELL_SIZE.X + GAP)
	local holder = Ui.frame({
		Name = "Shell" .. index,
		Size = UDim2.fromOffset(SHELL_SIZE.X, SHELL_SIZE.Y),
		Position = UDim2.fromOffset(x, -SHELL_SIZE.Y),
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
	return { holder = holder, hull = hull, base = base, stroke = stroke, loaded = true }
end

local function build(weapon: Weapon)
	for _, shell in shells do
		shell.holder:Destroy()
	end
	shells = {}
	for i = 1, weapon.magSize do
		table.insert(shells, makeShell(i, weapon.magSize))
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
		-- Pulo ao entrar o cartucho
		local position = shell.holder.Position
		shell.holder.Position = position + UDim2.fromOffset(0, -4)
		TweenService:Create(shell.holder, FILL, { Position = position }):Play()
	end
end

local function step()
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
	-- Logo acima da borda da mira
	row.Position = UDim2.new(0.5, 0, 0.5, -(Crosshair.getShownRadius() + ABOVE))
end

function RoundIndicator.start()
	row = Ui.frame({
		Name = "RoundIndicator",
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = Crosshair.getRoot(),
	})
	-- Depois da mira (Camera + 3)
	RunService:BindToRenderStep("TheUnionRoundIndicator", Enum.RenderPriority.Camera.Value + 4, step)
end

return RoundIndicator
