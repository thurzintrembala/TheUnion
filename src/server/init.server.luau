--!strict
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MovementConfig"))
local MovementReplication = require(script:WaitForChild("MovementReplication"))
local DevCoverCourse = require(script:WaitForChild("DevCoverCourse"))

MovementReplication.start()

if MovementConfig.DevCourseInStudio and RunService:IsStudio() then
	DevCoverCourse.buildIfNoCover()
end
