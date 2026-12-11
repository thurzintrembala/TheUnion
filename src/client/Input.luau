--!strict
-- Lê teclado, mouse e gamepad e expõe ações nomeadas (MovementConfig.Keys).
-- O resto do código nunca olha para KeyCodes diretamente.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))

-- Nome de uma ação de MovementConfig.Keys: "Forward", "Back", "Left", "Right", "Sprint",
-- "Cover", "Roll", "SwapShoulder", "FreeMouse" ou "Aim".
export type Action = string

type Callback = () -> ()

local Input = {}

local bindings: { [EnumItem]: { Action } } = {}
local down: { [string]: number } = {} -- quantas teclas da ação estão pressionadas
local pressedCallbacks: { [string]: { Callback } } = {}
local releasedCallbacks: { [string]: { Callback } } = {}

local lookDelta = Vector2.zero
local stickMove = Vector2.zero
local stickLook = Vector2.zero

local STICK_DEADZONE = 0.18

for action, inputs in MovementConfig.Keys do
	for _, input in inputs do
		local list = bindings[input]
		if not list then
			list = {}
			bindings[input] = list
		end
		table.insert(list, action :: Action)
	end
end

local function fire(callbacks: { [string]: { Callback } }, action: Action)
	local list = callbacks[action]
	if list then
		for _, callback in list do
			task.spawn(callback)
		end
	end
end

local function actionsFor(input: InputObject): { Action }?
	return bindings[input.KeyCode] or bindings[input.UserInputType]
end

local function applyDeadzone(value: Vector2): Vector2
	local magnitude = value.Magnitude
	if magnitude < STICK_DEADZONE then
		return Vector2.zero
	end
	local scaled = (magnitude - STICK_DEADZONE) / (1 - STICK_DEADZONE)
	return value.Unit * math.min(scaled, 1)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	local actions = actionsFor(input)
	if not actions then
		return
	end
	for _, action in actions do
		local count = (down[action] or 0) + 1
		down[action] = count
		if count == 1 then
			fire(pressedCallbacks, action)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local actions = actionsFor(input)
	if not actions then
		return
	end
	for _, action in actions do
		local count = down[action]
		if count and count > 0 then
			down[action] = count - 1
			if count - 1 == 0 then
				fire(releasedCallbacks, action)
			end
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		lookDelta += Vector2.new(input.Delta.X, input.Delta.Y)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
		stickMove = applyDeadzone(Vector2.new(input.Position.X, input.Position.Y))
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stickLook = applyDeadzone(Vector2.new(input.Position.X, input.Position.Y) * Vector2.new(1, -1))
	end
end)

-- Ao perder o foco da janela, solta tudo para não ficar "andando sozinho".
UserInputService.WindowFocusReleased:Connect(function()
	for action, count in down do
		if count > 0 then
			down[action] = 0
			fire(releasedCallbacks, action :: Action)
		end
	end
	stickMove = Vector2.zero
	stickLook = Vector2.zero
end)

-- Liga entradas extras a uma ação (usado por sistemas fora do movimento, como o
-- inventário e o combate, que têm as teclas na própria configuração).
function Input.bind(action: Action, inputs: { EnumItem })
	for _, input in inputs do
		local list = bindings[input]
		if not list then
			list = {}
			bindings[input] = list
		end
		if not table.find(list, action) then
			table.insert(list, action)
		end
	end
end

function Input.isDown(action: Action): boolean
	return (down[action] or 0) > 0
end

function Input.onPressed(action: Action, callback: Callback)
	local list = pressedCallbacks[action] or {}
	pressedCallbacks[action] = list
	table.insert(list, callback)
end

function Input.onReleased(action: Action, callback: Callback)
	local list = releasedCallbacks[action] or {}
	releasedCallbacks[action] = list
	table.insert(list, callback)
end

-- Vetor de movimento no espaço da câmera: X = direita, Y = frente. Magnitude até 1.
function Input.getMoveVector(): Vector2
	local keyboard = Vector2.new(
		(if Input.isDown("Right") then 1 else 0) - (if Input.isDown("Left") then 1 else 0),
		(if Input.isDown("Forward") then 1 else 0) - (if Input.isDown("Back") then 1 else 0)
	)
	local combined = keyboard + stickMove
	if combined.Magnitude > 1 then
		combined = combined.Unit
	end
	return combined
end

-- Pixels de mouse acumulados desde a última chamada.
function Input.consumeLookDelta(): Vector2
	local delta = lookDelta
	lookDelta = Vector2.zero
	return delta
end

-- Analógico direito, de -1 a 1 em cada eixo (Y positivo = para baixo).
function Input.getStickLook(): Vector2
	return stickLook
end

return Input
