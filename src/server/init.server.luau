--!strict
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local MovementReplication = require(script:WaitForChild("MovementReplication"))
local DevCoverCourse = require(script:WaitForChild("DevCoverCourse"))
local StandardCharacter = require(script:WaitForChild("StandardCharacter"))
local Inventory = require(script:WaitForChild("Inventory"))
local GearVisuals = require(script:WaitForChild("GearVisuals"))
local PlayerStats = require(script:WaitForChild("PlayerStats"))
local Combat = require(script:WaitForChild("Combat"))
local TalentRuntime = require(script:WaitForChild("TalentRuntime"))
local WeaponVisuals = require(script:WaitForChild("WeaponVisuals"))
local DevShootingRange = require(script:WaitForChild("DevShootingRange"))
local AmmoCrate = require(script:WaitForChild("AmmoCrate"))
local Workbench = require(script:WaitForChild("Workbench"))

Inventory.start()
GearVisuals.start()
PlayerStats.start()
TalentRuntime.start()
Combat.start()
AmmoCrate.start()
Workbench.start()
WeaponVisuals.start()
StandardCharacter.start()

MovementReplication.start()

if MovementConfig.DevCourseInStudio and RunService:IsStudio() then
	DevCoverCourse.buildIfNoCover()
end
-- Depois do campo de coberturas: o campo de tiro também cria coberturas marcadas.
DevShootingRange.start()
