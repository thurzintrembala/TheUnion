--!strict
-- Interface mínima do movimento: retícula central, marcador da cobertura alvo
-- (um chevron no ponto para onde o personagem vai correr) e dica de botão.
-- Tudo feito com instâncias de UI, sem imagens externas.

local Players = game:GetService("Players")

local Hud = {}

local gui: ScreenGui
local reticle: Frame
local hint: TextLabel
local markerAttachment: Attachment
local markerGui: BillboardGui
local markerLabel: TextLabel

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

	markerGui = Instance.new("BillboardGui")
	markerGui.Size = UDim2.fromOffset(48, 48)
	markerGui.AlwaysOnTop = true
	markerGui.LightInfluence = 0
	markerGui.Adornee = markerAttachment
	markerGui.Enabled = false
	markerGui.ResetOnSpawn = false
	markerGui.Parent = playerGui

	markerLabel = Instance.new("TextLabel")
	markerLabel.Size = UDim2.fromScale(1, 1)
	markerLabel.BackgroundTransparency = 1
	markerLabel.Font = Enum.Font.GothamBlack
	markerLabel.TextScaled = true
	markerLabel.Text = "⌄"
	markerLabel.TextColor3 = Color3.fromRGB(255, 140, 40)
	markerLabel.TextStrokeTransparency = 0.3
	markerLabel.Parent = markerGui
end

-- Mostra o marcador sobre a posição alvo (ou esconde com nil).
function Hud.setTarget(position: Vector3?)
	if not markerGui then
		return
	end
	if position then
		markerAttachment.WorldPosition = position + Vector3.new(0, 1.2, 0)
		markerGui.Enabled = true
	else
		markerGui.Enabled = false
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
