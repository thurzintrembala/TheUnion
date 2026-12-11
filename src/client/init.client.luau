--!strict
-- Ponto de entrada do cliente: HUD, poses procedurais e o controlador de movimento
-- (câmera por cima do ombro, corrida, rolamento e cobertura), inventário e equipamentos.

local Hud = require(script:WaitForChild("Hud"))
local Pose = require(script:WaitForChild("Pose"))
local Locomotion = require(script:WaitForChild("Locomotion"))
local InventoryState = require(script:WaitForChild("InventoryState"))
local InventoryMenu = require(script:WaitForChild("InventoryMenu"))
local StatsPanel = require(script:WaitForChild("StatsPanel"))

Hud.start()
Pose.start()
Locomotion.start()
InventoryState.start()
InventoryMenu.start()
StatsPanel.start()
