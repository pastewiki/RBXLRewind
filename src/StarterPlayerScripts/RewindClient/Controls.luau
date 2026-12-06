local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))
local Util = require(script.Parent:WaitForChild("Util"))

local Settings = Config.Controls
local Attributes = Util.Attributes

local player = Players.LocalPlayer

local Controls = {}

local function disableModernControls()
	if Util.setModernInputContext("CharacterContext", false) then
		return
	end
	local module = Util.findPlayerModule()
	if not module then
		return
	end
	local ok, playerModule = pcall(require, module)
	if ok and type(playerModule) == "table" and type(playerModule.GetControls) == "function" then
		playerModule:GetControls():Disable()
	end
end

local function isKeyDown(...)
	for _, keyCode in { ... } do
		if UserInputService:IsKeyDown(keyCode) then
			return true
		end
	end
	return false
end

local function getKeyboardState()
	if UserInputService:GetFocusedTextBox() then
		return 0, 0, false
	end
	local forward = 0
	local strafe = 0
	if isKeyDown(Enum.KeyCode.W, Enum.KeyCode.Up) then
		forward += 1
	end
	if isKeyDown(Enum.KeyCode.S, Enum.KeyCode.Down) then
		forward -= 1
	end
	if isKeyDown(Enum.KeyCode.D) then
		strafe += 1
	end
	if isKeyDown(Enum.KeyCode.A) then
		strafe -= 1
	end
	return forward, strafe, isKeyDown(Enum.KeyCode.Space)
end

local function getGamepadState()
	local stick = Vector2.zero
	local jump = false
	if not UserInputService:GetGamepadConnected(Enum.UserInputType.Gamepad1) then
		return stick, jump
	end
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local position = Vector2.new(input.Position.X, input.Position.Y)
			if position.Magnitude > Settings.GamepadDeadzone then
				stick = position
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonA and input.UserInputState == Enum.UserInputState.Begin then
			jump = true
		end
	end
	return stick, jump
end

local function flatten(vector)
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude < 1e-4 then
		return nil
	end
	return flat.Unit
end

local function canJump(humanoid)
	local state = humanoid:GetState()
	return not humanoid.PlatformStand
		and state ~= Enum.HumanoidStateType.Jumping
		and state ~= Enum.HumanoidStateType.Freefall
		and state ~= Enum.HumanoidStateType.Landed
end

local function canTurn(humanoid)
	local state = humanoid:GetState()
	return not humanoid.Sit
		and not humanoid.PlatformStand
		and state ~= Enum.HumanoidStateType.Climbing
		and state ~= Enum.HumanoidStateType.Seated
		and state ~= Enum.HumanoidStateType.Dead
end

local function engineFacesCamera()
	local ok, rotationType = pcall(function()
		return UserGameSettings.RotationType
	end)
	return ok and rotationType == Enum.RotationType.CameraRelative
end

local jumpHeldLastFrame = false

local function update()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	local camera = workspace.CurrentCamera
	if not root or not camera or humanoid.Health <= 0 then
		return
	end

	local forward, strafe, jumpDown = getKeyboardState()
	local stick, gamepadJump = getGamepadState()
	forward += stick.Y
	strafe += stick.X
	jumpDown = jumpDown or gamepadJump

	local look = flatten(camera.CFrame.LookVector) or flatten(-camera.CFrame.UpVector) or Vector3.new(0, 0, -1)
	local right = Vector3.new(-look.Z, 0, look.X)
	local move = look * forward + right * strafe
	if move.Magnitude > 1 then
		move = move.Unit
	end
	humanoid:Move(move, false)

	if jumpDown and (Settings.HoldToRejump or not jumpHeldLastFrame) and canJump(humanoid) then
		humanoid.Jump = true
	end
	jumpHeldLastFrame = jumpDown

	local faceCamera = player:GetAttribute(Attributes.FaceCamera) == true
	if faceCamera and not engineFacesCamera() then
		humanoid.AutoRotate = false
		if canTurn(humanoid) then
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
		end
	else
		humanoid.AutoRotate = true
	end
end

function Controls.start()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return
	end
	disableModernControls()
	player.CharacterAdded:Connect(function()
		task.defer(disableModernControls)
	end)
	Util.bindRenderStep("RewindControls", Enum.RenderPriority.Camera.Value + 2, update)
end

return Controls
