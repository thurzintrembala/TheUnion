--!strict
-- Ponto de entrada do cliente: HUD, poses procedurais e o controlador de movimento
-- (câmera por cima do ombro, corrida, rolamento e cobertura), inventário, equipamentos e combate.

local Hud = require(script:WaitForChild("Hud"))
local Pose = require(script:WaitForChild("Pose"))
local Locomotion = require(script:WaitForChild("Locomotion"))
local InventoryState = require(script:WaitForChild("InventoryState"))
local InventoryMenu = require(script:WaitForChild("InventoryMenu"))
local StatsPanel = require(script:WaitForChild("StatsPanel"))
local WeaponPose = require(script:WaitForChild("WeaponPose"))
local CombatClient = require(script:WaitForChild("CombatClient"))
local Crosshair = require(script:WaitForChild("Crosshair"))
local HitMarkers = require(script:WaitForChild("HitMarkers"))
local TargetBars = require(script:WaitForChild("TargetBars"))
local CombatHud = require(script:WaitForChild("CombatHud"))

Hud.start()
Pose.start()
Locomotion.start()
InventoryState.start()
InventoryMenu.start()
StatsPanel.start()
WeaponPose.start()
CombatClient.start()
Crosshair.start()
HitMarkers.start()
TargetBars.start()
CombatHud.start()
