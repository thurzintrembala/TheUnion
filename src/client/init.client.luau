--!strict
-- Ponto de entrada do cliente: HUD, poses procedurais e o controlador de movimento
-- (câmera por cima do ombro, corrida, rolamento e cobertura).

local Hud = require(script:WaitForChild("Hud"))
local Pose = require(script:WaitForChild("Pose"))
local Locomotion = require(script:WaitForChild("Locomotion"))

Hud.start()
Pose.start()
Locomotion.start()
