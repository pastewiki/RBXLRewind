local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")
local StarterGui = game:GetService("StarterGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local FRAME_STEP = 1 / 60

local Util = {}

Util.Attributes = {
	CameraEnabled = "RewindCameraEnabled",
	FaceCamera = "RewindFaceCamera",
	ZoomStyle = "RewindZoomStyle",
}

function Util.findPlayerModule()
	local playerScripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
	return StarterPlayer:FindFirstChild("PlayerModule") or (playerScripts and playerScripts:FindFirstChild("PlayerModule"))
end

function Util.setModernInputContext(contextName, enabled)
	local module = Util.findPlayerModule()
	local contexts = module and module:FindFirstChild("InputContexts")
	local context = contexts and contexts:FindFirstChild(contextName)
	if context and context:IsA("InputContext") then
		context.Enabled = enabled
		return true
	end
	return false
end

function Util.setCoreGuiEnabled(coreGuiType, enabled)
	for _ = 1, 20 do
		if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreGuiType, enabled) then
			return true
		end
		task.wait(0.5)
	end
	return false
end

function Util.bindRenderStep(name, priority, callback)
	local accumulator = 0
	RunService:BindToRenderStep(name, priority, function(dt)
		if Config.PaceAt60FPS then
			accumulator += dt
			if accumulator < FRAME_STEP then
				return
			end
			dt = math.min(accumulator, FRAME_STEP * 4)
			accumulator %= FRAME_STEP
		end
		callback(dt)
	end)
end

return Util
