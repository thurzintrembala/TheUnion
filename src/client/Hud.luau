--!strict
-- Interface mínima do movimento: retícula central, marcador da cobertura alvo
-- (um chevron no ponto para onde o personagem vai correr) e dica de botão.
-- Tudo feito com instâncias de UI, sem imagens externas.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Hud = {}

local MARKER_WIDTH = 2.2 -- studs
local MARKER_HEIGHT = 0.9 -- studs
local MARKER_FLARE = 14 -- graus que cada haste abre para fora
local MARKER_COLOR = Color3.fromRGB(255, 140, 40)
local GLIDE = 14 -- quão rápido o marcador corre até o novo ponto (1/s)
local SNAP_DISTANCE = 14 -- studs: além disso ele salta em vez de correr
local FADE = 12 -- aparecer/sumir (1/s)
local LOST_GRACE = 0.12 -- s: perdas breves do alvo não piscam o marcador
local LINK_THICKNESS = 1 -- px
local LINK_ALPHA = 0.45 -- opacidade máxima da linha de ligação

local gui: ScreenGui
local reticle: Frame
local hint: TextLabel
local markerAttachment: Attachment
local markerGui: BillboardGui
local markerBars: { Frame } = {}
local link: Frame

-- Estado do marcador suavizado
local goal: Vector3? = nil
local origin: BasePart? = nil
local lastGoalAt = 0
local shown: Vector3? = nil
local alpha = 0
local render: (dt: number) -> () -- definida mais abaixo

local function dot(parent: Instance, size: UDim2, position: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

function Hud.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "MovementHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true

	reticle = Instance.new("Frame")
	reticle.Name = "Reticle"
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Position = UDim2.fromScale(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(28, 28)
	reticle.BackgroundTransparency = 1
	reticle.Parent = gui
	dot(reticle, UDim2.fromOffset(3, 3), UDim2.fromScale(0.5, 0.5))
	dot(reticle, UDim2.fromOffset(2, 7), UDim2.fromScale(0.5, 0.05))
	dot(reticle, UDim2.fromOffset(2, 7), UDim2.fromScale(0.5, 0.95))
	dot(reticle, UDim2.fromOffset(7, 2), UDim2.fromScale(0.05, 0.5))
	dot(reticle, UDim2.fromOffset(7, 2), UDim2.fromScale(0.95, 0.5))

	hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -48)
	hint.Size = UDim2.fromOffset(420, 28)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamMedium
	hint.TextSize = 18
	hint.TextColor3 = Color3.new(1, 1, 1)
	hint.TextStrokeTransparency = 0.5
	hint.Text = ""
	hint.Parent = gui

	gui.Parent = playerGui

	markerAttachment = Instance.new("Attachment")
	markerAttachment.Name = "CoverTargetMarker"
	markerAttachment.Parent = workspace.Terrain

	-- Marcador em "U" no pé da cobertura: base horizontal e hastes curtas, levemente
	-- abertas. O tamanho é em studs, então ele diminui com a distância como um objeto do mundo.
	markerGui = Instance.new("BillboardGui")
	markerGui.Name = "CoverTargetMarker"
	markerGui.Size = UDim2.fromScale(MARKER_WIDTH, MARKER_HEIGHT)
	markerGui.AlwaysOnTop = true
	markerGui.LightInfluence = 0
	markerGui.Adornee = markerAttachment
	markerGui.Enabled = false
	markerGui.ResetOnSpawn = false
	markerGui.Parent = playerGui

	local function bar(name: string, size: UDim2, position: UDim2, anchor: Vector2, rotation: number)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = anchor
		frame.Size = size
		frame.Position = position
		frame.Rotation = rotation
		frame.BackgroundColor3 = MARKER_COLOR
		frame.BorderSizePixel = 0
		frame.Parent = markerGui
		table.insert(markerBars, frame)
	end
	local thickness = 0.16 -- espessura das linhas, em fração da altura do marcador
	-- Base
	bar("Base", UDim2.fromScale(0.86, thickness), UDim2.fromScale(0.5, 1), Vector2.new(0.5, 1), 0)
	-- Hastes curtas, abertas para fora
	bar("Left", UDim2.fromScale(thickness * MARKER_HEIGHT / MARKER_WIDTH, 0.62), UDim2.fromScale(0.07, 1), Vector2.new(0, 1), -MARKER_FLARE)
	bar("Right", UDim2.fromScale(thickness * MARKER_HEIGHT / MARKER_WIDTH, 0.62), UDim2.fromScale(0.93, 1), Vector2.new(1, 1), MARKER_FLARE)

	link = Instance.new("Frame")
	link.Name = "CoverLink"
	link.AnchorPoint = Vector2.new(0.5, 0.5)
	link.BackgroundColor3 = MARKER_COLOR
	link.BorderSizePixel = 0
	link.Visible = false
	link.ZIndex = 0
	link.Parent = gui
	-- Mais apagada perto do personagem, mais viva perto do marcador
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	fade.Parent = link

	RunService:BindToRenderStep("TheUnionCoverMarker", Enum.RenderPriority.Camera.Value + 2, render)
end

-- Linha finíssima do centro do personagem até a base do marcador, só como detalhe visual.
local function drawLink(camera: Camera, from: Vector3, to: Vector3, opacity: number)
	local a = camera:WorldToViewportPoint(from)
	local b = camera:WorldToViewportPoint(to)
	if opacity <= 0.01 or a.Z <= 0 or b.Z <= 0 then
		link.Visible = false
		return
	end
	local pa = Vector2.new(a.X, a.Y)
	local pb = Vector2.new(b.X, b.Y)
	local delta = pb - pa
	local length = delta.Magnitude
	if length < 2 then
		link.Visible = false
		return
	end
	local mid = (pa + pb) / 2
	link.Position = UDim2.fromOffset(mid.X, mid.Y)
	link.Size = UDim2.fromOffset(length, LINK_THICKNESS)
	link.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	link.BackgroundTransparency = 1 - LINK_ALPHA * opacity
	link.Visible = true
end

render = function(dt: number)
	local now = os.clock()
	local wanted = goal
	local visible = wanted ~= nil or (now - lastGoalAt) < LOST_GRACE

	if wanted then
		local current = shown
		if not current or alpha < 0.05 or (wanted - current).Magnitude > SNAP_DISTANCE then
			shown = wanted
		else
			shown = current:Lerp(wanted, 1 - math.exp(-GLIDE * dt))
		end
	end

	local target = if visible then 1 else 0
	alpha += (target - alpha) * (1 - math.exp(-FADE * dt))
	if not visible and alpha < 0.02 then
		alpha = 0
		shown = nil
	end

	local position = shown
	if not position or alpha <= 0 then
		markerGui.Enabled = false
		link.Visible = false
		return
	end
	markerAttachment.WorldPosition = position + Vector3.new(0, MARKER_HEIGHT / 2 + 0.05, 0)
	for _, bar in markerBars do
		bar.BackgroundTransparency = 1 - alpha
	end
	markerGui.Enabled = true

	local camera = workspace.CurrentCamera
	local from = origin
	if camera and from and from.Parent then
		drawLink(camera, from.Position, position, alpha)
	else
		link.Visible = false
	end
end

-- Define o ponto do marcador (base no chão junto à face da cobertura) e a peça de
-- onde sai a linha de ligação; nil esconde. O marcador corre suavemente até o
-- ponto pedido em vez de saltar entre posições exatas.
function Hud.setTarget(position: Vector3?, from: BasePart?)
	if not markerGui then
		return
	end
	goal = position
	if position then
		lastGoalAt = os.clock()
		origin = from
	end
end

function Hud.setHint(text: string)
	if hint then
		hint.Text = text
	end
end

function Hud.setReticleVisible(visible: boolean)
	if reticle then
		reticle.Visible = visible
	end
end

return Hud
