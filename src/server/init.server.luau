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

Inventory.start()
GearVisuals.start()
PlayerStats.start()
StandardCharacter.start()

MovementReplication.start()

if MovementConfig.DevCourseInStudio and RunService:IsStudio() then
	DevCoverCourse.buildIfNoCover()
end
