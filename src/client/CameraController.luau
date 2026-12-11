--!strict
-- Câmera por cima do ombro: órbita com mouse/analógico, troca de ombro suave,
-- zoom ao mirar, FOV maior ao correr, pivô mais baixo na cobertura baixa e
-- colisão com o cenário para a câmera não atravessar paredes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local Input = require(script.Parent:WaitForChild("Input"))

local Cfg = MovementConfig.Camera

export type Mode = {
	aiming: boolean,
	sprinting: boolean,
	inCover: boolean,
	lowCover: boolean,
}

local CameraController = {}

local yaw = 0
local pitch = math.rad(-8)
local shoulderTarget = 1 -- 1 = ombro direito, -1 = esquerdo
local shoulder = Cfg.ShoulderOffset
local distance = Cfg.Distance
local pivotHeight = Cfg.PivotHeight
local fov = Cfg.FieldOfView
local collisionDistance = Cfg.Distance
local mode: Mode = { aiming = false, sprinting = false, inCover = false, lowCover = false }
local cursorFree = false -- um menu aberto pediu o cursor livre
local aimFieldOfView = Cfg.AimFieldOfView -- a arma na mão pode mudar o zoom da mira
-- Coice: deslocamento separado da mira do jogador, que volta sozinho a zero.
local recoilPitch = 0
local recoilYaw = 0
local RECOIL_RETURN = 7 -- quão rápido o coice volta (por segundo)
local RECOIL_HOLD = 0.12 -- só começa a voltar depois deste tempo sem disparar
local lastRecoil = -math.huge

local function alpha(dt: number, speed: number?): number
	return 1 - math.exp(-(speed or Cfg.Smoothing) * dt)
end

local function collisionParams(): RaycastParams
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = exclude
	p.RespectCanCollide = true
	return p
end

function CameraController.setMode(newMode: Mode)
	mode = newMode
end

-- Libera o cursor e congela a rotação da câmera (menus abertos).
function CameraController.setCursorFree(free: boolean)
	cursorFree = free
end

-- Zoom da mira da arma atual (nil volta ao padrão da câmera).
function CameraController.setAimFieldOfView(value: number?)
	aimFieldOfView = value or Cfg.AimFieldOfView
end

function CameraController.getPitch(): number
	return math.clamp(pitch + recoilPitch, Cfg.MinPitch, Cfg.MaxPitch)
end

-- Coice: sobe a câmera (radianos) e desvia para o lado. O deslocamento volta sozinho
-- quando o jogador para de atirar; o movimento do mouse continua livre por cima.
function CameraController.addRecoil(up: number, side: number)
	recoilPitch = math.min(recoilPitch + up, math.rad(6))
	recoilYaw += side
	lastRecoil = os.clock()
end

function CameraController.getShoulder(): number
	return shoulderTarget
end

function CameraController.setShoulder(side: number)
	if side ~= 0 then
		shoulderTarget = if side > 0 then 1 else -1
	end
end

function CameraController.swapShoulder()
	shoulderTarget = -shoulderTarget
end

function CameraController.getYaw(): number
	return yaw
end

function CameraController.setYaw(value: number)
	yaw = value
end

-- Frente e direita da câmera projetadas no chão.
function CameraController.getFlatBasis(): (Vector3, Vector3)
	local forward = CFrame.Angles(0, yaw, 0).LookVector
	local right = forward:Cross(Vector3.yAxis)
	return forward, right
end

function CameraController.update(dt: number, root: BasePart?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end

	local freeMouse = cursorFree or Input.isDown("FreeMouse")
	UserInputService.MouseBehavior = if freeMouse then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = freeMouse

	-- Rotação
	local sensitivityScale = if mode.aiming then Cfg.AimSensitivityScale else 1
	local mouse = Input.consumeLookDelta()
	if freeMouse then
		mouse = Vector2.zero
	end
	local stick = Input.getStickLook()
	yaw -= (mouse.X * Cfg.MouseSensitivity + stick.X * Cfg.GamepadSensitivity * dt) * sensitivityScale
	pitch -= (mouse.Y * Cfg.MouseSensitivity + stick.Y * Cfg.GamepadSensitivity * dt) * sensitivityScale
	pitch = math.clamp(pitch, Cfg.MinPitch, Cfg.MaxPitch)

	if not root then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable

	-- Alvos suaves
	local targetDistance = if mode.aiming
		then Cfg.AimDistance
		elseif mode.inCover then Cfg.CoverDistance
		else Cfg.Distance
	local targetShoulder = shoulderTarget * (if mode.aiming then Cfg.AimShoulderOffset else Cfg.ShoulderOffset)
	local targetPivot = if mode.inCover and mode.lowCover and not mode.aiming
		then Cfg.PivotHeightLowCover
		else Cfg.PivotHeight
	local targetFov = if mode.aiming
		then aimFieldOfView
		elseif mode.sprinting then Cfg.SprintFieldOfView
		else Cfg.FieldOfView

	local a = alpha(dt)
	distance += (targetDistance - distance) * a
	shoulder += (targetShoulder - shoulder) * alpha(dt, Cfg.Smoothing * 0.7)
	pivotHeight += (targetPivot - pivotHeight) * alpha(dt, Cfg.Smoothing * 0.6)
	fov += (targetFov - fov) * a
	camera.FieldOfView = fov

	local recoilReturn = if os.clock() - lastRecoil > RECOIL_HOLD then math.exp(-RECOIL_RETURN * dt) else 1
	recoilPitch *= recoilReturn
	recoilYaw *= recoilReturn
	local viewPitch = math.clamp(pitch + recoilPitch, Cfg.MinPitch, Cfg.MaxPitch)
	local rotation = CFrame.Angles(0, yaw + recoilYaw, 0) * CFrame.Angles(viewPitch, 0, 0)
	local pivot = root.Position + Vector3.new(0, pivotHeight, 0)
	local params = collisionParams()

	-- Primeiro desloca para o lado (ombro), depois para trás, checando colisão em cada trecho.
	local side = rotation.RightVector * shoulder + rotation.UpVector * Cfg.HeightOffset
	local sideHit = workspace:Spherecast(pivot, Cfg.CollisionRadius, side, params)
	local shoulderPoint = if sideHit then pivot + side.Unit * math.max(sideHit.Distance - 0.05, 0) else pivot + side

	local back = rotation.LookVector * -distance
	local backHit = workspace:Spherecast(shoulderPoint, Cfg.CollisionRadius, back, params)
	local wanted = if backHit then math.max(backHit.Distance - 0.1, 0.3) else distance
	-- Aproxima rápido ao bater, afasta devagar
	if wanted < collisionDistance then
		collisionDistance = wanted
	else
		collisionDistance += (wanted - collisionDistance) * alpha(dt, 6)
	end
	collisionDistance = math.min(collisionDistance, distance)

	camera.CFrame = CFrame.new(shoulderPoint + rotation.LookVector * -collisionDistance) * rotation
	camera.Focus = CFrame.new(pivot)
end

return CameraController
