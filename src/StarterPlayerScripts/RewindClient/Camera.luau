local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))
local Util = require(script.Parent:WaitForChild("Util"))
local Cursor = require(script.Parent:WaitForChild("Cursor"))

local Settings = Config.Camera
local Attributes = Util.Attributes
local ACTION_PRIORITY = 3000

local player = Players.LocalPlayer

local Camera = {}

local rotateInput = Vector2.zero
local cameraLook = Vector3.new(0, -math.sin(math.rad(Settings.DefaultAngle)), -1).Unit
local currentZoom = Settings.DefaultZoom
local actualZoom = Settings.DefaultZoom
local lateZoomPosition = Settings.DefaultZoom
local lateZoomVelocity = 0
local isFirstPerson = false
local rightMouseDown = false
local middleMouseDown = false
local turningLeft = false
local turningRight = false
local shiftLocked = false
local managingCamera = false
local thumbstick = Vector2.zero
local lastThumbstickRotate = nil
local lastThumbstickPos = Vector2.zero
local lastThumbstickVelocity = nil
local gamepadSpeed = 0
local shiftLockIcon = nil
local lastPopAmount = 0
local lastZoomLevel = 0
local lastTransparency = nil
local lastCharacter = nil
local lastTransparencyUpdate = os.clock()
local transparencyDirty = true
local transparencyCharacter = nil
local transparencyConnections = {}

local function isEnabled()
	return player:GetAttribute(Attributes.CameraEnabled) == true
end

local function isEarlyZoom()
	return player:GetAttribute(Attributes.ZoomStyle) ~= "Late2018"
end

local function isShiftLocked()
	return Settings.ShiftLockEnabled and shiftLocked
end

local function isPanning()
	return rightMouseDown or middleMouseDown
end

local function isFinite(n)
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function getYInvert()
	local ok, invert = pcall(UserGameSettings.GetCameraYInvertValue, UserGameSettings)
	return if ok then invert else 1
end

local function setRotationType(rotationType)
	pcall(function()
		if UserGameSettings.RotationType ~= rotationType then
			UserGameSettings.RotationType = rotationType
		end
	end)
end

local function getZoomLimits()
	local minZoom = player.CameraMinZoomDistance
	return minZoom, math.max(player.CameraMaxZoomDistance, minZoom)
end

local function updateFirstPerson()
	local threshold = if isEarlyZoom() then Settings.FirstPersonZoom else Settings.LateFirstPersonZoom
	isFirstPerson = currentZoom < threshold
end

local function zoomCamera(desiredZoom)
	local minZoom, maxZoom = getZoomLimits()
	if player.CameraMode == Enum.CameraMode.LockFirstPerson then
		currentZoom = 0
	else
		currentZoom = math.clamp(desiredZoom, minZoom, maxZoom)
	end
	updateFirstPerson()
	return currentZoom
end

local function rk4Integrator(position, velocity, t)
	local direction = if velocity < 0 then -1 else 1
	local function acceleration(p)
		return direction * math.max(1, (p / 3.3) + 0.5)
	end
	local a1 = acceleration(position)
	local v2 = velocity + a1 * (t / 2)
	local a2 = acceleration(position + velocity * (t / 2))
	local v3 = velocity + a2 * (t / 2)
	local a3 = acceleration(position + v2 * (t / 2))
	local v4 = velocity + a3 * t
	return position + (velocity + 2 * v2 + 2 * v3 + v4) * (t / 6)
end

local function zoomCameraBy(zoomScale, steps)
	if isEarlyZoom() then
		zoomCamera(rk4Integrator(actualZoom, zoomScale, 1))
		return
	end
	local goal = currentZoom + steps * Settings.LateZoomWheelStep * (1 + currentZoom * Settings.LateZoomAcceleration)
	local minZoom = getZoomLimits()
	if steps < 0 and goal < Settings.LateFirstPersonZoom then
		goal = minZoom
	elseif steps > 0 and currentZoom < Settings.LateFirstPersonZoom then
		goal = math.max(goal, Settings.LateFirstPersonZoom + 0.5)
	end
	zoomCamera(goal)
end

local function resetLateZoom()
	lateZoomPosition = currentZoom
	lateZoomVelocity = 0
end

local function stepLateZoom(dt)
	if isEarlyZoom() then
		resetLateZoom()
		return currentZoom
	end
	local stiffness = Settings.LateZoomStiffness
	local offset = lateZoomPosition - currentZoom
	local decay = math.exp(-stiffness * dt)
	lateZoomPosition = currentZoom + (offset * (1 + stiffness * dt) + lateZoomVelocity * dt) * decay
	lateZoomVelocity = (lateZoomVelocity * (1 - stiffness * dt) - offset * stiffness * stiffness * dt) * decay
	if math.abs(lateZoomPosition - currentZoom) < 0.001 and math.abs(lateZoomVelocity) < 0.001 then
		resetLateZoom()
	end
	return lateZoomPosition
end

local function rotateVector(startVector, xyRotate)
	local startCFrame = CFrame.lookAt(Vector3.zero, startVector)
	return (CFrame.Angles(0, -xyRotate.X, 0) * startCFrame * CFrame.Angles(-xyRotate.Y, 0, 0)).LookVector
end

local function rotateCamera(startLook, xyRotate)
	local startVertical = math.asin(math.clamp(startLook.Y, -1, 1))
	local yTheta = math.clamp(xyRotate.Y, -Settings.MaxPitch + startVertical, -Settings.MinPitch + startVertical)
	return rotateVector(startLook, Vector2.new(xyRotate.X, yTheta))
end

local function findAngleBetweenXZVectors(vec2, vec1)
	return math.atan2(vec1.X * vec2.Z - vec1.Z * vec2.X, vec1.X * vec2.X + vec1.Z * vec2.Z)
end

local function rotateByAngleAndRound(look, rotateAngle, roundAmount)
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-4 then
		return 0
	end
	flat = flat.Unit
	local currentAngle = math.atan2(flat.Z, flat.X)
	local newAngle = math.floor((currentAngle + rotateAngle) / roundAmount + 0.5) * roundAmount
	return newAngle - currentAngle
end

local function getSubjectPosition(camera)
	local subject = camera.CameraSubject
	if not subject then
		return nil
	end
	if subject:IsA("Humanoid") then
		local root = subject.RootPart
		if subject:GetState() == Enum.HumanoidStateType.Dead then
			local head = subject.Parent and subject.Parent:FindFirstChild("Head")
			local part = if head and head:IsA("BasePart") then head else root
			return part and part.Position
		end
		if not root then
			return nil
		end
		local heightOffset = Settings.HeadOffset
		if subject.RigType == Enum.HumanoidRigType.R15 then
			local scale = subject:FindFirstChild("BodyHeightScale")
			heightOffset = Settings.R15HeadOffset * (if scale and scale:IsA("NumberValue") then scale.Value else 1)
		end
		return root.CFrame.Position + root.CFrame:VectorToWorldSpace(heightOffset + subject.CameraOffset)
	elseif subject:IsA("VehicleSeat") then
		return subject.CFrame.Position + subject.CFrame:VectorToWorldSpace(Settings.SeatOffset)
	elseif subject:IsA("SkateboardPlatform") then
		return subject.Position + Settings.SeatOffset
	elseif subject:IsA("BasePart") then
		return subject.Position
	elseif subject:IsA("Model") then
		return subject:GetPivot().Position
	end
	return nil
end

local function isTransparencyTarget(object)
	return object:IsA("BasePart") or object:IsA("Decal")
end

local function isValidTransparencyPart(object)
	return isTransparencyTarget(object) and object:FindFirstAncestorOfClass("Tool") == nil
end

local function clearTransparency()
	for _, connection in transparencyConnections do
		connection:Disconnect()
	end
	transparencyConnections = {}
	if transparencyCharacter then
		for _, descendant in transparencyCharacter:GetDescendants() do
			if isTransparencyTarget(descendant) then
				descendant.LocalTransparencyModifier = 0
			end
		end
	end
	transparencyCharacter = nil
	lastTransparency = nil
	transparencyDirty = true
end

local function watchTransparency(character)
	if character == transparencyCharacter then
		return
	end
	clearTransparency()
	transparencyCharacter = character
	if not character then
		return
	end
	table.insert(transparencyConnections, character.DescendantAdded:Connect(function(object)
		if isValidTransparencyPart(object) then
			transparencyDirty = true
		elseif isTransparencyTarget(object) then
			object.LocalTransparencyModifier = 0
		end
	end))
	table.insert(transparencyConnections, character.DescendantRemoving:Connect(function(object)
		if isTransparencyTarget(object) then
			object.LocalTransparencyModifier = 0
		end
	end))
end

local function getSubjectCharacter(camera)
	local subject = camera.CameraSubject
	if subject and subject:IsA("Humanoid") then
		return subject.Parent
	elseif subject and subject:IsA("VehicleSeat") and subject.Occupant then
		return subject.Occupant.Parent
	end
	return nil
end

local function updateTransparency(camera)
	local now = os.clock()
	local character = getSubjectCharacter(camera)
	watchTransparency(character)
	if not character then
		lastTransparencyUpdate = now
		return
	end
	local transparency = 0
	if Settings.TransparencyEnabled then
		local distance = (camera.Focus.Position - camera.CFrame.Position).Magnitude
		transparency = (7 - distance) / 5
		if transparency < 0.5 then
			transparency = 0
		end
		if lastTransparency then
			local delta = transparency - lastTransparency
			if transparency < 1 and lastTransparency < 0.95 then
				local maxDelta = Settings.MaxTransparencyTweenRate * (now - lastTransparencyUpdate)
				delta = math.clamp(delta, -maxDelta, maxDelta)
			end
			transparency = lastTransparency + delta
		else
			transparencyDirty = true
		end
		transparency = math.clamp(math.floor(transparency * 100 + 0.5) / 100, 0, 1)
	end
	if transparencyDirty or lastTransparency ~= transparency then
		for _, descendant in character:GetDescendants() do
			if isValidTransparencyPart(descendant) then
				descendant.LocalTransparencyModifier = transparency
			end
		end
		transparencyDirty = false
		lastTransparency = transparency
	end
	lastTransparencyUpdate = now
end

local function getPopperIgnoreList(camera)
	local ignore = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local subject = camera.CameraSubject
	if subject and subject:IsA("VehicleSeat") then
		for _, part in subject:GetConnectedParts(true) do
			table.insert(ignore, part)
		end
	end
	return ignore
end

local function applyPopper(camera, subjectPosition, dt)
	local subject = camera.CameraSubject
	if not Settings.PopperEnabled or not subject then
		return
	end
	if not (subject:IsA("Humanoid") or subject:IsA("VehicleSeat") or subject:IsA("SkateboardPlatform")) then
		return
	end
	local cameraCFrame = camera.CFrame
	local ok, largest = pcall(camera.GetLargestCutoffDistance, camera, getPopperIgnoreList(camera))
	if not ok then
		largest = 0
	end
	local zoomLevel = (cameraCFrame.Position - camera.Focus.Position).Magnitude
	if math.abs(zoomLevel - lastZoomLevel) > 0.001 then
		lastPopAmount = 0
	end
	local popAmount = math.max(largest, lastPopAmount)
	if popAmount > 0 then
		camera.CFrame = cameraCFrame + cameraCFrame.LookVector * popAmount
		lastPopAmount = math.max(popAmount - Settings.PopRestoreRate * dt * 60, 0)
	end
	lastZoomLevel = zoomLevel
	if isShiftLocked() and not isFirstPerson and (camera.CFrame.Position - camera.Focus.Position).Magnitude < 1 then
		camera.Focus = CFrame.new(subjectPosition)
		camera.CFrame = CFrame.lookAt(subjectPosition - Settings.MinRenderZoom * cameraLook, subjectPosition)
	end
end

local function sCurveTransform(t)
	t = math.clamp(t, -1, 1)
	if t >= 0 then
		return (Settings.GamepadCurveK * t) / (Settings.GamepadCurveK - t + 1)
	end
	return -((Settings.GamepadCurveLowerK * -t) / (Settings.GamepadCurveLowerK + t + 1))
end

local function toSCurveSpace(t)
	return (1 + Settings.GamepadCurveDeadzone) * (2 * math.abs(t) - 1) - Settings.GamepadCurveDeadzone
end

local function fromSCurveSpace(t)
	return t / 2 + 0.5
end

local function gamepadLinearToCurve(position)
	local function onAxis(axisValue)
		local sign = if axisValue < 0 then -1 else 1
		local point = fromSCurveSpace(sCurveTransform(toSCurveSpace(math.abs(axisValue)))) * sign
		return math.clamp(point, -1, 1)
	end
	return Vector2.new(onAxis(position.X), onAxis(position.Y))
end

local function updateGamepad()
	local gamepadPan = gamepadLinearToCurve(thumbstick)
	local now = os.clock()
	if gamepadPan == Vector2.zero then
		lastThumbstickRotate = nil
		if lastThumbstickPos == Vector2.zero then
			gamepadSpeed = 0
		end
	end
	local finalConstant = 0
	if lastThumbstickRotate and now > lastThumbstickRotate then
		local elapsed = (now - lastThumbstickRotate) * 10
		gamepadSpeed = math.min(gamepadSpeed + Settings.GamepadMaxSpeed * ((elapsed * elapsed) / Settings.GamepadRampSeconds), Settings.GamepadMaxSpeed)
		local velocity = (gamepadPan - lastThumbstickPos) / (now - lastThumbstickRotate)
		if lastThumbstickVelocity then
			local velocityDelta = (velocity - lastThumbstickVelocity).Magnitude
			if velocityDelta > 12 then
				gamepadSpeed = math.min(gamepadSpeed * (20 / velocityDelta), Settings.GamepadMaxSpeed)
			end
		end
		finalConstant = gamepadSpeed
		if Settings.UseRobloxGamepadSensitivity then
			local ok, sensitivity = pcall(function()
				return UserGameSettings.GamepadCameraSensitivity
			end)
			if ok then
				finalConstant = sensitivity * gamepadSpeed
			end
		end
		lastThumbstickVelocity = velocity
	end
	lastThumbstickPos = gamepadPan
	lastThumbstickRotate = now
	return Vector2.new(gamepadPan.X * finalConstant, gamepadPan.Y * finalConstant * Settings.GamepadYSensitivity * getYInvert())
end

local function refreshShiftLockIcon()
	if shiftLockIcon then
		shiftLockIcon.Image = if shiftLocked then Settings.ShiftLockOnIcon else Settings.ShiftLockOffIcon
	end
end

local function toggleShiftLock()
	if Settings.ShiftLockEnabled and isEnabled() then
		shiftLocked = not shiftLocked
		refreshShiftLockIcon()
	end
end

local function createShiftLockButton()
	if not Settings.ShowShiftLockButton or not Settings.ShiftLockEnabled or UserInputService.TouchEnabled then
		return
	end
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ControlGui"
	screenGui.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.Name = "BottomLeftControl"
	frame.Size = UDim2.new(0, 130, 0, 46)
	frame.Position = UDim2.new(0, 0, 1, -46)
	frame.BackgroundTransparency = 1
	frame.Parent = screenGui
	shiftLockIcon = Instance.new("ImageButton")
	shiftLockIcon.Name = "MouseLockLabel"
	shiftLockIcon.Size = UDim2.new(0, 31, 0, 31)
	shiftLockIcon.Position = UDim2.new(0, 12, 0, 2)
	shiftLockIcon.BackgroundTransparency = 1
	shiftLockIcon.Parent = frame
	refreshShiftLockIcon()
	shiftLockIcon.MouseButton1Click:Connect(toggleShiftLock)
	screenGui.Parent = player:WaitForChild("PlayerGui")
	player:GetAttributeChangedSignal(Attributes.CameraEnabled):Connect(function()
		screenGui.Enabled = isEnabled()
	end)
end

local function onCameraKeys(_, inputState, inputObject)
	if not isEnabled() then
		return Enum.ContextActionResult.Pass
	end
	local key = inputObject.KeyCode
	if inputState == Enum.UserInputState.Begin then
		if key == Enum.KeyCode.I then
			zoomCameraBy(-Settings.KeyZoomScale, -1)
		elseif key == Enum.KeyCode.O then
			zoomCameraBy(Settings.KeyZoomScale, 1)
		elseif key == Enum.KeyCode.ButtonR3 then
			if Settings.GamepadZoomToggleEnabled then
				zoomCamera(if currentZoom > Settings.MinRenderZoom then 0 else Settings.GamepadZoomOutDistance)
			end
		elseif not isPanning() then
			local eighthTurn = math.pi / 4
			if key == Enum.KeyCode.Left then
				turningLeft = true
			elseif key == Enum.KeyCode.Right then
				turningRight = true
			elseif key == Enum.KeyCode.Comma then
				rotateInput += Vector2.new(rotateByAngleAndRound(cameraLook, -eighthTurn * 0.75, eighthTurn), 0)
			elseif key == Enum.KeyCode.Period then
				rotateInput += Vector2.new(rotateByAngleAndRound(cameraLook, eighthTurn * 0.75, eighthTurn), 0)
			elseif key == Enum.KeyCode.PageUp then
				rotateInput += Vector2.new(0, math.rad(15))
			elseif key == Enum.KeyCode.PageDown then
				rotateInput += Vector2.new(0, math.rad(-15))
			end
		end
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		if key == Enum.KeyCode.Left then
			turningLeft = false
		elseif key == Enum.KeyCode.Right then
			turningRight = false
		end
	end
	return Enum.ContextActionResult.Pass
end

local function onShiftLock(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		toggleShiftLock()
	end
	return Enum.ContextActionResult.Pass
end

local function onWheel(_, inputState, inputObject)
	if inputState == Enum.UserInputState.Change and isEnabled() then
		local direction = math.clamp(-inputObject.Position.Z, -1, 1)
		zoomCameraBy(direction * Settings.WheelZoomScale, direction)
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function onPanButton(_, inputState, inputObject)
	local down = inputState == Enum.UserInputState.Begin
	if inputObject.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMouseDown = down
	else
		middleMouseDown = down
	end
	return Enum.ContextActionResult.Pass
end

local function onInputChanged(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if not isEnabled() or not (isPanning() or isFirstPerson or isShiftLocked()) then
			return
		end
		local delta = Vector2.new(input.Delta.X, input.Delta.Y * getYInvert())
		local multiplier = Settings.SensitivityMultiplier
		if Settings.UseRobloxSensitivitySetting then
			multiplier *= UserGameSettings.MouseSensitivity
		end
		rotateInput += (delta / Settings.MouseReferenceSize) * Settings.MouseSensitivity * multiplier
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local position = Vector2.new(input.Position.X, -input.Position.Y)
		thumbstick = if position.Magnitude > Settings.ThumbstickDeadzone then position else Vector2.zero
	end
end

local function onWindowFocusReleased()
	rightMouseDown = false
	middleMouseDown = false
	turningLeft = false
	turningRight = false
end

local function onCharacterAdded(character)
	local humanoid = character:WaitForChild("Humanoid", 5)
	local previousCharacter = lastCharacter
	lastCharacter = character
	local camera = workspace.CurrentCamera
	if humanoid and camera and player.Character == character then
		local subject = camera.CameraSubject
		if subject == nil
			or not subject:IsDescendantOf(workspace)
			or (previousCharacter ~= nil and subject:IsDescendantOf(previousCharacter))
		then
			camera.CameraSubject = humanoid
		end
	end
	local start = os.clock()
	while os.clock() - start < 0.3 and (humanoid == nil or humanoid.RootPart == nil) do
		task.wait()
	end
	if humanoid and humanoid.RootPart and player.Character == character then
		local look = humanoid.RootPart.CFrame.LookVector - Vector3.new(0, math.sin(math.rad(Settings.DefaultAngle)), 0)
		if look.Magnitude > 1e-4 then
			local desired = look.Unit
			local horizontalShift = findAngleBetweenXZVectors(desired, cameraLook)
			local verticalShift = math.asin(math.clamp(cameraLook.Y, -1, 1)) - math.asin(math.clamp(desired.Y, -1, 1))
			rotateInput = Vector2.new(if isFinite(horizontalShift) then horizontalShift else 0, if isFinite(verticalShift) then verticalShift else 0)
		end
	end
	task.wait()
	zoomCamera(Settings.DefaultZoom)
	resetLateZoom()
end

local function releaseCamera(camera)
	if not managingCamera then
		return
	end
	managingCamera = false
	Util.setModernInputContext("CameraContext", true)
	camera.CameraType = Enum.CameraType.Custom
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIcon = ""
	player:SetAttribute(Attributes.FaceCamera, false)
	setRotationType(Enum.RotationType.MovementRelative)
	clearTransparency()
end

local function updateMouseBehavior()
	local facesCamera = isFirstPerson or isShiftLocked()
	setRotationType(if facesCamera then Enum.RotationType.CameraRelative else Enum.RotationType.MovementRelative)
	if facesCamera then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif isPanning() then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	UserInputService.MouseIcon = if isShiftLocked() then Settings.MouseLockIcon else Cursor.getIcon()
end

local function takeControl(camera)
	if camera.CameraType == Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Scriptable
		if not managingCamera then
			Util.setModernInputContext("CameraContext", false)
		end
		managingCamera = true
		return true
	end
	return camera.CameraType == Enum.CameraType.Scriptable and managingCamera
end

local function update(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not isEnabled() or not takeControl(camera) then
		releaseCamera(camera)
		rotateInput = Vector2.zero
		return
	end

	local delta = math.min(Settings.MaxRotateDelta, dt)
	local gamepadRotation = updateGamepad()
	if gamepadRotation ~= Vector2.zero then
		rotateInput += gamepadRotation * delta
	end
	local angle = (if turningLeft then -Settings.KeyRotateSpeed else 0) + (if turningRight then Settings.KeyRotateSpeed else 0)
	if angle ~= 0 then
		rotateInput += Vector2.new(math.rad(angle * delta), 0)
	end

	local subjectPosition = getSubjectPosition(camera)
	if not subjectPosition then
		rotateInput = Vector2.zero
		return
	end

	local zoom = math.max(stepLateZoom(dt), Settings.MinRenderZoom)
	cameraLook = rotateCamera(cameraLook, rotateInput)
	rotateInput = Vector2.zero

	if isShiftLocked() and not isFirstPerson then
		local offset = Vector3.new(cameraLook.X, 0, cameraLook.Z):Cross(Vector3.yAxis)
		if offset.Magnitude > 1e-4 then
			subjectPosition += offset.Unit * Settings.ShiftLockOffset
		end
	end

	camera.Focus = CFrame.new(subjectPosition)
	camera.CFrame = CFrame.lookAt(subjectPosition - zoom * cameraLook, subjectPosition)

	applyPopper(camera, subjectPosition, dt)
	actualZoom = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	updateTransparency(camera)
	updateMouseBehavior()
	player:SetAttribute(Attributes.FaceCamera, isFirstPerson or isShiftLocked())
end

local function bindInputs()
	ContextActionService:BindActionAtPriority("RewindCameraKeys", onCameraKeys, false, ACTION_PRIORITY,
		Enum.KeyCode.I, Enum.KeyCode.O, Enum.KeyCode.Left, Enum.KeyCode.Right,
		Enum.KeyCode.Comma, Enum.KeyCode.Period, Enum.KeyCode.PageUp, Enum.KeyCode.PageDown, Enum.KeyCode.ButtonR3)
	ContextActionService:BindActionAtPriority("RewindShiftLock", onShiftLock, false, ACTION_PRIORITY,
		Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)
	ContextActionService:BindActionAtPriority("RewindCameraWheel", onWheel, false, ACTION_PRIORITY,
		Enum.UserInputType.MouseWheel)
	ContextActionService:BindActionAtPriority("RewindCameraPan", onPanButton, false, ACTION_PRIORITY,
		Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseButton3)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.WindowFocusReleased:Connect(onWindowFocusReleased)
end

function Camera.start()
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return
	end

	Util.setModernInputContext("CameraContext", false)
	player:SetAttribute(Attributes.CameraEnabled, true)
	player:SetAttribute(Attributes.FaceCamera, false)
	if player:GetAttribute(Attributes.ZoomStyle) == nil then
		player:SetAttribute(Attributes.ZoomStyle, Settings.ZoomStyle)
	end

	task.spawn(createShiftLockButton)
	bindInputs()

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end

	for _, property in { "CameraMode", "CameraMaxZoomDistance", "CameraMinZoomDistance" } do
		player:GetPropertyChangedSignal(property):Connect(function()
			zoomCamera(currentZoom)
		end)
	end
	player:GetAttributeChangedSignal(Attributes.ZoomStyle):Connect(function()
		resetLateZoom()
		updateFirstPerson()
	end)

	Util.bindRenderStep("RewindCamera", Enum.RenderPriority.Camera.Value, update)
end

return Camera
