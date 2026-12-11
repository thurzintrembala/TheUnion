--!strict
-- Marcadores de acerto.
--   1) Um "x" pequeno no ponto exato onde cada projétil pegou no alvo, projetado na tela
--      e acompanhando a câmera por um instante. Na escopeta aparece um por bago, então
--      dá para ver o espalhamento dentro do círculo.
--   2) Quatro traços diagonais em volta da mira quando o tiro acerta um alvo: brancos,
--      amarelos no crítico, vermelhos e maiores ao abater. Escudo quebrado pisca azul.
--   3) Números de dano subindo do ponto de acerto (amarelo no crítico).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CombatClient = require(script.Parent:WaitForChild("CombatClient"))
local Ui = require(script.Parent:WaitForChild("Ui"))

type Marker = {
	frame: Frame,
	world: Vector3,
	born: number,
	life: number,
	rise: number, -- pixels que sobe durante a vida (números de dano)
}

local HitMarkers = {}

local POINT_LIFE = 0.35
local NUMBER_LIFE = 0.9
local CENTER_LIFE = 0.18

local gui: ScreenGui
local layer: Frame
local center: Frame
local centerBars: { Frame } = {}
local centerShown = -math.huge
local centerScale = 1
local markers: { Marker } = {}

local function cross(parent: Instance, size: number, color: Color3): Frame
	local frame = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	for _, rotation in { 45, -45 } do
		local line = Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 2),
			Rotation = rotation,
			BackgroundColor3 = color,
			Parent = frame,
		})
		Ui.stroke(line, Color3.new(0, 0, 0), 1, 0.6)
	end
	return frame
end

local function addMarker(frame: Frame, world: Vector3, life: number, rise: number)
	table.insert(markers, { frame = frame, world = world, born = os.clock(), life = life, rise = rise })
end

local function flashCenter(color: Color3, scale: number)
	centerShown = os.clock()
	centerScale = scale
	for _, line in centerBars do
		line.BackgroundColor3 = color
	end
end

local function onShot(_weapon, hits: { CombatClient.ShotHit })
	local any = false
	for _, hit in hits do
		if hit.onTarget then
			any = true
			addMarker(cross(layer, 12, Color3.fromRGB(255, 255, 255)), hit.position, POINT_LIFE, 0)
		end
	end
	if any then
		flashCenter(Color3.fromRGB(255, 255, 255), 1)
	end
end

local function onConfirm(reports: { CombatClient.HitReport })
	-- Soma por alvo para não empilhar 9 números da escopeta
	local byTarget: { [any]: { amount: number, crit: boolean, position: Vector3, count: number } } = {}
	local killed = false
	local crit = false
	local broke = false
	for _, report in reports do
		local key = report.target or report
		local entry = byTarget[key]
		if not entry then
			entry = { amount = 0, crit = false, position = Vector3.zero, count = 0 }
			byTarget[key] = entry
		end
		entry.amount += report.amount
		entry.crit = entry.crit or report.crit
		entry.position += report.position
		entry.count += 1
		killed = killed or report.killed
		crit = crit or report.crit
		broke = broke or report.shieldBroken
	end

	for _, entry in byTarget do
		local label = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(120, 24),
			Text = tostring(math.floor(entry.amount + 0.5)),
			Font = Ui.FontBold,
			TextSize = if entry.crit then 22 else 18,
			TextColor3 = if entry.crit then Ui.Colors.Crit else Color3.fromRGB(255, 255, 255),
			TextStrokeTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		local holder = Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(120, 24),
			BackgroundTransparency = 1,
			Parent = layer,
		})
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Parent = holder
		local jitter = Vector3.new((math.random() - 0.5) * 0.8, 1 + math.random() * 0.4, 0)
		addMarker(holder, entry.position / entry.count + jitter, NUMBER_LIFE, 40)
	end

	if killed then
		flashCenter(Ui.Colors.Health, 1.6)
	elseif broke then
		flashCenter(Ui.Colors.Shield, 1.3)
	elseif crit then
		flashCenter(Ui.Colors.Crit, 1.15)
	end
end

local function step()
	local camera = workspace.CurrentCamera
	local now = os.clock()
	for index = #markers, 1, -1 do
		local marker = markers[index]
		local age = now - marker.born
		if age >= marker.life or not camera then
			marker.frame:Destroy()
			table.remove(markers, index)
		else
			local screen, onScreen = camera:WorldToViewportPoint(marker.world)
			marker.frame.Visible = onScreen
			local t = age / marker.life
			marker.frame.Position = UDim2.fromOffset(screen.X, screen.Y - marker.rise * t)
			local fade = math.clamp((t - 0.5) * 2, 0, 1)
			for _, descendant in marker.frame:GetDescendants() do
				if descendant:IsA("TextLabel") then
					descendant.TextTransparency = fade
					descendant.TextStrokeTransparency = 0.4 + 0.6 * fade
				elseif descendant:IsA("Frame") and descendant.BackgroundTransparency < 1 then
					descendant.BackgroundTransparency = fade
				end
			end
		end
	end

	local centerAge = now - centerShown
	center.Visible = centerAge < CENTER_LIFE
	if center.Visible then
		local size = 26 * centerScale * (1 + centerAge * 1.5)
		center.Size = UDim2.fromOffset(size, size)
	end
end

function HitMarkers.start()
	gui = Ui.new("ScreenGui", {
		Name = "HitMarkers",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
	})
	layer = Ui.frame({
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	-- Traços diagonais em volta da mira (só os cantos de um "x" grande)
	center = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local rotation = if (corner.X == corner.Y) then 45 else -45
		local line = Ui.frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(corner.X, corner.Y),
			Size = UDim2.fromOffset(8, 2),
			Rotation = rotation,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			Parent = center,
		})
		Ui.stroke(line, Color3.new(0, 0, 0), 1, 0.6)
		table.insert(centerBars, line)
	end

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	CombatClient.onShot(onShot)
	CombatClient.onHitConfirm(onConfirm)
	RunService.RenderStepped:Connect(step)
end

return HitMarkers
