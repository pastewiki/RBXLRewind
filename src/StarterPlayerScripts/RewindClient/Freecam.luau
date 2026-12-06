local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local Freecam = {}

local function removeFreecam(child)
	if child.Name == "Freecam" then
		task.defer(child.Destroy, child)
	end
end

function Freecam.start()
	if not Config.DisableFreecam then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(removeFreecam)
	for _, child in playerGui:GetChildren() do
		removeFreecam(child)
	end
end

return Freecam
