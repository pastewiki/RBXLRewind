local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))
local PlayerList = require(script.Parent:WaitForChild("PlayerList"))

local Settings = Config.Health
local COLUMN_WIDTH = Settings.ColumnWidth
local SEP_WIDTH = Settings.NameLeaderboardSepWidth

local TopbarLeaderstats = {}

local function isSmallTouchScreen()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1000, 1000)
	return UserInputService.TouchEnabled and (viewport.Y < 500 or viewport.X < 700)
end

local function isPortrait()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1, 0)
	return viewport.Y > viewport.X
end

local function createColumnLabel(name, text, font, y, parent)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Size = UDim2.new(1, 0, 0, 10)
	label.Position = UDim2.new(0, 0, 0, y)
	label.Font = font
	label.TextSize = 14
	label.BorderSizePixel = 0
	label.BackgroundTransparency = 1
	label.TextColor3 = Settings.FontColor
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.AutoLocalize = false
	label.Parent = parent
	return label
end

function TopbarLeaderstats.create(parent)
	local item = {}
	local columns = {}
	local resized = Instance.new("BindableEvent")
	item.Resized = resized.Event

	local container = Instance.new("ImageButton")
	container.Name = "LeaderstatsContainer"
	container.Size = UDim2.new(0, 0, 1, 0)
	container.AutoButtonColor = false
	container.Image = ""
	container.BackgroundTransparency = 1
	container.Parent = parent
	item.Container = container

	function item.getWidth()
		return container.Size.X.Offset
	end

	function item.setColumns(columnsList)
		local smallTouchScreen = isSmallTouchScreen()
		local numColumns = #columnsList
		for _, oldColumn in columns do
			oldColumn:Destroy()
		end
		columns = {}
		local count = 0
		for index, columnData in columnsList do
			if not smallTouchScreen or index <= 1 then
				local columnFrame = Instance.new("Frame")
				columnFrame.Name = "Column" .. index
				columnFrame.Size = UDim2.new(0, COLUMN_WIDTH + (if index == numColumns then 0 else SEP_WIDTH), 1, 0)
				columnFrame.Position = UDim2.new(0, SEP_WIDTH + (COLUMN_WIDTH + SEP_WIDTH) * (index - 1), 0, 0)
				columnFrame.BackgroundTransparency = 1
				createColumnLabel("ColumnName", columnData.Name, Enum.Font.SourceSans, 4, columnFrame)
				createColumnLabel("ColumnValue", columnData.Text, Enum.Font.SourceSansBold, 19, columnFrame)
				columnFrame.Parent = container
				columns[columnData.Name] = columnFrame
				count += 1
			end
		end
		local width = (COLUMN_WIDTH + SEP_WIDTH) * count
		container.Size = UDim2.new(0, width, 1, 0)
		container.Position = UDim2.new(1, -width, 0, 0)
		resized:Fire(width)
	end

	function item.updateColumnValue(columnName, value)
		local column = columns[columnName]
		local columnValue = column and column:FindFirstChild("ColumnValue")
		if columnValue then
			columnValue.Text = tostring(value)
		end
	end

	item.setColumns(PlayerList.getStats())
	PlayerList.LeaderstatsChanged:Connect(function(stats)
		if not isPortrait() then
			item.setColumns(stats)
		end
	end)
	PlayerList.StatChanged:Connect(item.updateColumnValue)
	container.MouseButton1Click:Connect(PlayerList.toggle)

	return item
end

return TopbarLeaderstats
