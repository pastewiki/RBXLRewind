local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local Settings = Config.Cursor
local player = Players.LocalPlayer

local Cursor = {}

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local legacyMouse = nil
local toolMice = setmetatable({}, { __mode = "k" })

local function watchTool(tool)
	if not tool:IsA("Tool") or toolMice[tool] ~= nil then
		return
	end
	toolMice[tool] = false
	tool.Equipped:Connect(function(mouse)
		toolMice[tool] = mouse
	end)
end

local function watchContainer(container)
	for _, child in container:GetChildren() do
		watchTool(child)
	end
	container.ChildAdded:Connect(watchTool)
end

local function equippedToolIcon()
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local mouse = tool and toolMice[tool]
	return if mouse then mouse.Icon else ""
end

local backpack = player:FindFirstChildOfClass("Backpack")
if backpack then
	watchContainer(backpack)
end
player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watchContainer(child)
	end
end)
if player.Character then
	watchContainer(player.Character)
end
player.CharacterAdded:Connect(watchContainer)

local function findClickDetector(part)
	local current = part
	while current and current ~= workspace do
		local detector = current:FindFirstChildOfClass("ClickDetector")
		if detector then
			return detector
		end
		current = current.Parent
	end
	return nil
end

function Cursor.getIcon()
	if not Settings.Enabled then
		return ""
	end
	legacyMouse = legacyMouse or player:GetMouse()
	if legacyMouse.Icon ~= "" or equippedToolIcon() ~= "" then
		return ""
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return Settings.DefaultIcon
	end
	local mouseLocation = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouseLocation.X, mouseLocation.Y)
	raycastParams.FilterDescendantsInstances = { player.Character }
	local result = workspace:Raycast(ray.Origin, ray.Direction * Settings.RayLength, raycastParams)
	if not result then
		return Settings.DefaultIcon
	end
	local detector = findClickDetector(result.Instance)
	if not detector then
		return Settings.DefaultIcon
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and (root.Position - result.Position).Magnitude > detector.MaxActivationDistance then
		return Settings.DefaultIcon
	end
	if detector.CursorIcon ~= "" then
		return detector.CursorIcon
	end
	return Settings.ClickableIcon
end

return Cursor
