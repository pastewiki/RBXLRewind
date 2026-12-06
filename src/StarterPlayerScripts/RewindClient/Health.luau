local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))
local Util = require(script.Parent:WaitForChild("Util"))
local PlayerList = require(script.Parent:WaitForChild("PlayerList"))
local TopbarLeaderstats = require(script.Parent:WaitForChild("TopbarLeaderstats"))

local Settings = Config.Health

local player = Players.LocalPlayer

local Health = {}

local COLOR_SAMPLES = {
	{ color = Settings.RedColor, position = 0.1 },
	{ color = Settings.YellowColor, position = 0.5 },
	{ color = Settings.GreenColor, position = 0.8 },
}
local MIN_SAMPLE = COLOR_SAMPLES[1]
local MAX_SAMPLE = COLOR_SAMPLES[#COLOR_SAMPLES]

local function getHealthColor(healthPercent)
	if healthPercent < MIN_SAMPLE.position then
		return MIN_SAMPLE.color
	elseif healthPercent > MAX_SAMPLE.position then
		return MAX_SAMPLE.color
	end
	local numerator = Vector3.zero
	local denominator = 0
	for _, sample in COLOR_SAMPLES do
		local distance = healthPercent - sample.position
		local color = Vector3.new(sample.color.R, sample.color.G, sample.color.B)
		if distance == 0 then
			return sample.color
		end
		local weight = 1 / (distance * distance)
		numerator += weight * color
		denominator += weight
	end
	local result = numerator / denominator
	return Color3.new(result.X, result.Y, result.Z)
end

local function createLabel(name, text, font, textSize, size, position, parent)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Font = font
	label.TextSize = textSize
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.TextColor3 = Settings.FontColor
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function createGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RewindHealth"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5

	local topbar = Instance.new("Frame")
	topbar.Name = "RightMenubar"
	topbar.BackgroundTransparency = 1
	topbar.Size = UDim2.new(1, 0, 0, Settings.TopbarThickness)
	topbar.Parent = gui

	local container = Instance.new("ImageButton")
	container.Name = "NameHealthContainer"
	container.AutoButtonColor = false
	container.Image = ""
	container.BackgroundTransparency = 1
	container.Parent = topbar

	local username = createLabel("Username", player.Name, Enum.Font.SourceSansBold, 14,
		UDim2.new(1, -14, 0, 18), UDim2.new(0, 7, 0, 0), container)
	local accountType = createLabel("AccountType", "", Enum.Font.SourceSans, 11,
		UDim2.new(1, -14, 0, 9), UDim2.new(0, 7, 0, 20), container)

	local healthContainer = Instance.new("Frame")
	healthContainer.Name = "HealthContainer"
	healthContainer.Size = UDim2.new(1, -14, 0, 3)
	healthContainer.Position = UDim2.new(0, 7, 1, -7)
	healthContainer.BorderSizePixel = 0
	healthContainer.BackgroundColor3 = Settings.BackgroundColor
	healthContainer.Parent = container

	local healthFill = Instance.new("Frame")
	healthFill.Name = "HealthFill"
	healthFill.Size = UDim2.new(1, 0, 1, 0)
	healthFill.BorderSizePixel = 0
	healthFill.BackgroundColor3 = Settings.GreenColor
	healthFill.Parent = healthContainer

	local hurtOverlay = Instance.new("ImageLabel")
	hurtOverlay.Name = "HurtOverlay"
	hurtOverlay.BackgroundTransparency = 1
	hurtOverlay.Image = Settings.HurtOverlayImage
	hurtOverlay.Position = UDim2.new(-10, 0, -10, 0)
	hurtOverlay.Size = UDim2.new(20, 0, 20, 0)
	hurtOverlay.Visible = false
	hurtOverlay.Parent = gui

	return {
		gui = gui,
		topbar = topbar,
		container = container,
		username = username,
		accountType = accountType,
		healthContainer = healthContainer,
		healthFill = healthFill,
		hurtOverlay = hurtOverlay,
	}
end

local function updateLayout(elements)
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1, 0)
	local isPortrait = viewport.Y > viewport.X
	local statsWidth = if elements.leaderstats then elements.leaderstats.getWidth() else 0
	local alignment = if isPortrait then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	elements.username.TextXAlignment = alignment
	elements.accountType.TextXAlignment = alignment
	if isPortrait then
		elements.container.Size = UDim2.new(0.3, 0, 1, 0)
		elements.container.AnchorPoint = Vector2.new(1, 0)
		elements.container.Position = UDim2.new(1, -statsWidth, 0, 0)
	else
		elements.container.Size = UDim2.new(0, Settings.ContainerWidth, 1, 0)
		elements.container.AnchorPoint = Vector2.new(0, 0)
		elements.container.Position = UDim2.new(1, -Settings.ContainerWidth - statsWidth, 0, 0)
	end
end

local function updateAccountType(label)
	local ok, under13 = pcall(player.GetUnder13, player)
	if ok then
		label.Text = if under13 then "Account: <13" else "Account: 13+"
	else
		label.Visible = false
	end
end

local function animateHurtOverlay(overlay)
	local hiddenSize = UDim2.new(20, 0, 20, 0)
	local hiddenPosition = UDim2.new(-10, 0, -10, 0)
	if not overlay:IsDescendantOf(game) then
		return
	end
	overlay:TweenSizeAndPosition(hiddenSize, hiddenPosition, Enum.EasingDirection.Out, Enum.EasingStyle.Linear, 0, true, function()
		overlay.Size = UDim2.new(1, 0, 1, 0)
		overlay.Position = UDim2.new(0, 0, 0, 0)
		overlay.Visible = true
		if overlay:IsDescendantOf(game) then
			overlay:TweenSizeAndPosition(hiddenSize, hiddenPosition, Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 10, false, function()
				overlay.Visible = false
			end)
		else
			overlay.Size = hiddenSize
			overlay.Position = hiddenPosition
		end
	end)
end

local function trackHumanoids(elements)
	local currentHumanoid = nil
	local healthConnection = nil
	local childConnections = {}

	local function watchHumanoid(humanoid)
		currentHumanoid = humanoid
		local lastHealth = humanoid.Health
		local function onHealthChanged(health)
			elements.healthContainer.Visible = currentHumanoid.Health ~= currentHumanoid.MaxHealth
			local healthPercent = if humanoid.MaxHealth > 0 then math.clamp(health / humanoid.MaxHealth, 0, 1) else 0
			local healthDelta = lastHealth - health
			if healthDelta >= humanoid.MaxHealth * Settings.HurtOverlayThreshold and health ~= humanoid.MaxHealth then
				animateHurtOverlay(elements.hurtOverlay)
			end
			elements.healthFill.Size = UDim2.new(healthPercent, 0, 1, 0)
			elements.healthFill.BackgroundColor3 = getHealthColor(healthPercent)
			lastHealth = health
		end
		if healthConnection then
			healthConnection:Disconnect()
		end
		healthConnection = humanoid.HealthChanged:Connect(onHealthChanged)
		onHealthChanged(lastHealth)
	end

	local function onCharacterAdded(character)
		for _, connection in childConnections do
			connection:Disconnect()
		end
		local function refresh()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid ~= currentHumanoid then
				watchHumanoid(humanoid)
			end
		end
		childConnections = {
			character.ChildAdded:Connect(refresh),
			character.ChildRemoved:Connect(refresh),
		}
		refresh()
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

function Health.start()
	Util.setCoreGuiEnabled(Enum.CoreGuiType.Health, false)

	local elements = createGui()
	elements.gui.Parent = player:WaitForChild("PlayerGui")

	elements.leaderstats = TopbarLeaderstats.create(elements.topbar)
	elements.leaderstats.Resized:Connect(function()
		updateLayout(elements)
	end)

	elements.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateLayout(elements)
	end)
	updateLayout(elements)

	elements.container.MouseButton1Click:Connect(PlayerList.toggle)

	task.defer(updateAccountType, elements.accountType)
	trackHumanoids(elements)
end

return Health
