local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))
local Util = require(script.Parent:WaitForChild("Util"))
local PlayerDropDown = require(script.Parent:WaitForChild("PlayerDropDown"))

local Settings = Config.PlayerList

local ENTRY_PAD = Settings.EntryPad
local TILE_SPACING = Settings.TileSpacing
local PLAYER_ENTRY_SIZE_Y = Settings.PlayerEntrySizeY
local TEAM_ENTRY_SIZE_Y = Settings.TeamEntrySizeY
local NAME_ENTRY_SIZE_X = Settings.NameEntrySizeX
local STAT_ENTRY_SIZE_X = Settings.StatEntrySizeX
local BG_TRANSPARENCY = Settings.BackgroundTransparency
local BG_COLOR = Settings.BackgroundColor
local BG_COLOR_TOP = Settings.TopBackgroundColor
local TEXT_COLOR = Settings.TextColor
local TEXT_STROKE_COLOR = Settings.TextStrokeColor
local TEXT_STROKE_TRANSPARENCY = Settings.TextStrokeTransparency
local NO_ICON_OFFSET = 18

local CUSTOM_ICONS = {
	["7210880"] = "rbxassetid://134032333",
	["13268404"] = "rbxassetid://113059239",
	["261"] = "rbxassetid://105897927",
	["20396599"] = "rbxassetid://161078086",
}

local ADMIN_ICON = "rbxasset://textures/ui/icon_admin-16.png"
local INTERN_ICON = "rbxasset://textures/ui/icon_intern-16.png"
local STAR_ICON = "rbxasset://textures/ui/icon_star-16.png"
local PLACE_OWNER_ICON = "rbxasset://textures/ui/icon_placeowner.png"
local BC_ICON = "rbxasset://textures/ui/icon_BC-16.png"
local TBC_ICON = "rbxasset://textures/ui/icon_TBC-16.png"
local OBC_ICON = "rbxasset://textures/ui/icon_OBC-16.png"
local BLOCKED_ICON = "rbxasset://textures/ui/PlayerList/BlockedIcon.png"
local FRIEND_ICON = "rbxasset://textures/ui/icon_friends_16.png"
local FRIEND_REQUEST_ICON = "rbxasset://textures/ui/icon_friendrequestsent_16.png"
local FRIEND_RECEIVED_ICON = "rbxasset://textures/ui/icon_friendrequestrecieved-16.png"

local ADMIN_GROUP_ID = 1200769
local INTERN_GROUP_ID = 2868472
local INTERN_GROUP_RANK = 100
local STAR_GROUP_ID = 4199740

local Player = Players.LocalPlayer

local PlayerList = {}

local leaderstatsChanged = Instance.new("BindableEvent")
local statChanged = Instance.new("BindableEvent")

PlayerList.LeaderstatsChanged = leaderstatsChanged.Event
PlayerList.StatChanged = statChanged.Event

local RobloxGui = nil
local Container = nil
local ScrollList = nil
local PopupClipFrame = nil
local playerDropDown = nil

local GameStats = {}
local PlayerEntries = {}
local TeamEntries = {}
local StatAddId = 0
local TeamAddId = 0
local NeutralTeam = nil
local IsShowingNeutralFrame = false
local LastSelectedFrame = nil
local LastSelectedPlayer = nil
local LastMaxScrollSize = 0
local isOpen = true
local updateLeaderstatFrames = nil

local function isSmallScreenDevice()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1000, 1000)
	return UserInputService.TouchEnabled and (viewport.Y < 500 or viewport.X < 700)
end

local function cachedGroupCheck(check)
	local cache = {}
	return function(player)
		if player.UserId <= 0 then
			return false
		end
		if cache[player.UserId] == nil then
			local ok, result = pcall(check, player)
			cache[player.UserId] = ok and result == true
		end
		return cache[player.UserId]
	end
end

local isPlayerAdmin = cachedGroupCheck(function(player)
	return player:IsInGroup(ADMIN_GROUP_ID)
end)
local isPlayerIntern = cachedGroupCheck(function(player)
	return player:GetRankInGroup(INTERN_GROUP_ID) >= INTERN_GROUP_RANK
end)
local isPlayerStar = cachedGroupCheck(function(player)
	return player:IsInGroup(STAR_GROUP_ID)
end)

local function getFriendStatusIcon(friendStatus)
	if friendStatus == Enum.FriendStatus.Friend then
		return FRIEND_ICON
	elseif friendStatus == Enum.FriendStatus.FriendRequestSent then
		return FRIEND_REQUEST_ICON
	elseif friendStatus == Enum.FriendStatus.FriendRequestReceived then
		return FRIEND_RECEIVED_ICON
	end
	return nil
end

local function getCustomPlayerIcon(player)
	if CUSTOM_ICONS[tostring(player.UserId)] then
		return nil
	end
	if isPlayerAdmin(player) then
		return ADMIN_ICON
	elseif isPlayerIntern(player) then
		return INTERN_ICON
	elseif isPlayerStar(player) then
		return STAR_ICON
	end
	return nil
end

local MEMBERSHIP_ICONS = {
	[Enum.MembershipType.BuildersClub] = BC_ICON,
	[Enum.MembershipType.TurboBuildersClub] = TBC_ICON,
	[Enum.MembershipType.OutrageousBuildersClub] = OBC_ICON,
}

local function getMembershipIcon(player)
	if PlayerDropDown.isBlocked(player.UserId) then
		return BLOCKED_ICON
	end
	local customIcon = CUSTOM_ICONS[tostring(player.UserId)]
	if customIcon then
		return customIcon
	end
	if player.UserId == game.CreatorId and game.CreatorType == Enum.CreatorType.User then
		return PLACE_OWNER_ICON
	end
	return MEMBERSHIP_ICONS[player.MembershipType] or ""
end

local function isValidStat(object)
	return object:IsA("StringValue") or object:IsA("IntValue") or object:IsA("BoolValue") or object:IsA("NumberValue")
end

local function sortPlayerEntries(a, b)
	if a.PrimaryStat == b.PrimaryStat then
		return a.Player.Name:upper() < b.Player.Name:upper()
	end
	if not a.PrimaryStat then
		return false
	end
	if not b.PrimaryStat then
		return true
	end
	local statA = tonumber(a.PrimaryStat) or a.PrimaryStat
	local statB = tonumber(b.PrimaryStat) or b.PrimaryStat
	if type(statA) ~= type(statB) then
		statA = tostring(statA)
		statB = tostring(statB)
	end
	return statA > statB
end

local function sortLeaderStats(a, b)
	if a.IsPrimary ~= b.IsPrimary then
		return a.IsPrimary
	end
	if a.Priority == b.Priority then
		return a.AddId < b.AddId
	end
	return a.Priority < b.Priority
end

local function sortTeams(a, b)
	if a.TeamScore == b.TeamScore then
		return a.Id < b.Id
	end
	if not a.TeamScore then
		return false
	end
	if not b.TeamScore then
		return true
	end
	return a.TeamScore < b.TeamScore
end

local function createEntryFrame(name, sizeYOffset, isTopStat)
	local containerFrame = Instance.new("Frame")
	containerFrame.Name = name
	containerFrame.Size = UDim2.new(1, 0, 0, sizeYOffset)
	containerFrame.BackgroundTransparency = 1

	local nameFrame = Instance.new("TextButton")
	nameFrame.Name = "BGFrame"
	nameFrame.Size = UDim2.new(0, NAME_ENTRY_SIZE_X, 0, sizeYOffset)
	nameFrame.BackgroundTransparency = if isTopStat then 0 else BG_TRANSPARENCY
	nameFrame.BackgroundColor3 = if isTopStat then BG_COLOR_TOP else BG_COLOR
	nameFrame.BorderSizePixel = 0
	nameFrame.AutoButtonColor = false
	nameFrame.AutoLocalize = false
	nameFrame.Text = ""
	nameFrame.Parent = containerFrame

	return containerFrame, nameFrame
end

local function createEntryNameText(name, text, position, size)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = name
	nameLabel.Position = position
	nameLabel.Size = size
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.SourceSans
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_COLOR
	nameLabel.TextStrokeTransparency = TEXT_STROKE_TRANSPARENCY
	nameLabel.TextStrokeColor3 = TEXT_STROKE_COLOR
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.ClipsDescendants = true
	nameLabel.AutoLocalize = false
	nameLabel.Text = text
	return nameLabel
end

local function createStatFrame(offset, parent, name, isTopStat)
	local statFrame = Instance.new("Frame")
	statFrame.Name = name
	statFrame.Size = UDim2.new(0, STAT_ENTRY_SIZE_X, 1, 0)
	statFrame.Position = UDim2.new(0, offset + TILE_SPACING, 0, 0)
	statFrame.BackgroundTransparency = if isTopStat then 0 else BG_TRANSPARENCY
	statFrame.BackgroundColor3 = if isTopStat then BG_COLOR_TOP else BG_COLOR
	statFrame.BorderSizePixel = 0
	statFrame.AutoLocalize = false
	statFrame.Parent = parent
	return statFrame
end

local function createStatText(parent, text, isTopStat, isTeamStat)
	local statText = Instance.new("TextLabel")
	statText.Name = "StatText"
	statText.Size = if isTopStat then UDim2.new(1, 0, 0.5, 0) else UDim2.new(1, 0, 1, 0)
	statText.Position = if isTopStat then UDim2.new(0, 0, 0.5, 0) else UDim2.new(0, 0, 0, 0)
	statText.BackgroundTransparency = 1
	statText.Font = if isTopStat or isTeamStat then Enum.Font.SourceSansBold else Enum.Font.SourceSans
	statText.TextSize = 14
	statText.TextColor3 = TEXT_COLOR
	statText.TextStrokeColor3 = TEXT_STROKE_COLOR
	statText.TextStrokeTransparency = TEXT_STROKE_TRANSPARENCY
	statText.AutoLocalize = false
	statText.Text = text
	statText.Active = true
	statText.Parent = parent

	if isTopStat then
		local statName = statText:Clone()
		statName.Name = "StatName"
		statName.Text = parent.Name
		statName.Position = UDim2.new(0, 0, 0, 0)
		statName.Font = Enum.Font.SourceSans
		statName.ClipsDescendants = true
		statName.Parent = parent
	end

	return statText
end

local function createImageIcon(image, name, xOffset, parent)
	local imageLabel = Instance.new("ImageLabel")
	imageLabel.Name = name
	imageLabel.Size = UDim2.new(0, 16, 0, 16)
	imageLabel.Position = UDim2.new(0.01, xOffset, 0.5, -8)
	imageLabel.BackgroundTransparency = 1
	imageLabel.Image = image
	imageLabel.BorderSizePixel = 0
	imageLabel.Parent = parent
	return imageLabel
end

local function getScoreValue(statObject)
	if statObject:IsA("BoolValue") then
		return if statObject.Value then 1 else 0
	end
	return statObject.Value
end

local THIN_CHARS = "[^%[iIl%.,']"

local function strWidth(str)
	return string.len(str) - math.floor(string.len(string.gsub(str, THIN_CHARS, "")) / 2)
end

local function formatNumber(value)
	local _, _, minusSign, int, fraction = tostring(value):find("([-]?)(%d+)([.]?%d*)")
	if not int then
		return tostring(value)
	end
	int = int:reverse():gsub("%d%d%d", "%1,")
	return minusSign .. int:reverse():gsub("^,", "") .. fraction
end

local function formatStatString(text)
	local numberValue = tonumber(text)
	if numberValue then
		text = formatNumber(numberValue)
	end
	if strWidth(text) <= Settings.MaxStatLength then
		return text
	end
	return string.sub(text, 1, Settings.MaxStatLength - 3) .. "..."
end

local function setScrollListSize()
	local teamSize = #TeamEntries * TEAM_ENTRY_SIZE_Y
	local playerSize = #PlayerEntries * PLAYER_ENTRY_SIZE_Y
	local spacing = #PlayerEntries * ENTRY_PAD + #TeamEntries * ENTRY_PAD
	local canvasSize = teamSize + playerSize + spacing
	if #TeamEntries > 0 and NeutralTeam and IsShowingNeutralFrame then
		canvasSize += TEAM_ENTRY_SIZE_Y + ENTRY_PAD
	end
	ScrollList.CanvasSize = UDim2.new(0, 0, 0, canvasSize)
	local newScrollListSize = math.min(canvasSize, Container.AbsoluteSize.Y)
	if ScrollList.Size.Y.Offset == LastMaxScrollSize then
		ScrollList.Size = UDim2.new(1, 0, 0, newScrollListSize)
	end
	LastMaxScrollSize = newScrollListSize
end

local function setPlayerEntryPositions()
	local position = 0
	for _, entry in PlayerEntries do
		entry.Frame.Position = UDim2.new(0, 0, 0, position)
		position += PLAYER_ENTRY_SIZE_Y + TILE_SPACING
	end
end

local function getPlayerTeamKey(player)
	if player.Neutral then
		return "Neutral"
	end
	return tostring(player.TeamColor)
end

local function setTeamEntryPositions()
	local teams = {}
	for _, teamEntry in TeamEntries do
		teams[tostring(teamEntry.Team.TeamColor)] = {}
	end
	teams.Neutral = {}

	for _, playerEntry in PlayerEntries do
		local key = getPlayerTeamKey(playerEntry.Player)
		table.insert(teams[key] or teams.Neutral, playerEntry)
	end

	local position = 0
	for _, teamEntry in TeamEntries do
		teamEntry.Frame.Position = UDim2.new(0, 0, 0, position)
		position += TEAM_ENTRY_SIZE_Y + TILE_SPACING
		for _, playerEntry in teams[tostring(teamEntry.Team.TeamColor)] do
			playerEntry.Frame.Position = UDim2.new(0, 0, 0, position)
			position += PLAYER_ENTRY_SIZE_Y + TILE_SPACING
		end
	end
	if NeutralTeam then
		NeutralTeam.Frame.Position = UDim2.new(0, 0, 0, position)
		position += TEAM_ENTRY_SIZE_Y + TILE_SPACING
		IsShowingNeutralFrame = #teams.Neutral > 0
		for _, playerEntry in teams.Neutral do
			playerEntry.Frame.Position = UDim2.new(0, 0, 0, position)
			position += PLAYER_ENTRY_SIZE_Y + TILE_SPACING
		end
	end
end

local function setEntryPositions()
	table.sort(PlayerEntries, sortPlayerEntries)
	if #TeamEntries > 0 then
		setTeamEntryPositions()
	else
		setPlayerEntryPositions()
	end
end

local function updateSocialIcon(newIcon, bgFrame)
	local socialIcon = bgFrame:FindFirstChild("SocialIcon")
	local nameFrame = bgFrame:FindFirstChild("PlayerName")
	local offset = 19
	if socialIcon then
		if newIcon then
			socialIcon.Image = newIcon
		else
			if nameFrame then
				local newSize = nameFrame.Size.X.Offset + socialIcon.Size.X.Offset + 2
				nameFrame.Size = UDim2.new(-0.01, newSize, 0.5, 0)
				nameFrame.Position = UDim2.new(0.01, offset, 0.245, 0)
			end
			socialIcon:Destroy()
		end
	elseif newIcon then
		socialIcon = createImageIcon(newIcon, "SocialIcon", offset, bgFrame)
		offset += socialIcon.Size.X.Offset + 2
		if nameFrame then
			nameFrame.Size = UDim2.new(-0.01, bgFrame.Size.X.Offset - offset, 0.5, 0)
			nameFrame.Position = UDim2.new(0.01, offset, 0.245, 0)
		end
	end
end

local function setFrameColor(frame, color)
	for _, childFrame in frame:GetChildren() do
		if childFrame:IsA("TextButton") or childFrame:IsA("Frame") then
			childFrame.BackgroundColor3 = color
		end
	end
end

local function popupHidden()
	if LastSelectedFrame then
		setFrameColor(LastSelectedFrame, BG_COLOR)
	end
	ScrollList.ScrollingEnabled = true
	LastSelectedFrame = nil
	LastSelectedPlayer = nil
end

local function onEntryFrameSelected(selectedFrame, selectedPlayer)
	if not Settings.DropDownEnabled then
		return
	end
	if selectedPlayer == Player or selectedPlayer.UserId <= 1 or Player.UserId <= 1 then
		return
	end
	if LastSelectedFrame == selectedFrame then
		playerDropDown:Hide()
		LastSelectedFrame = nil
		LastSelectedPlayer = nil
		return
	end
	if LastSelectedFrame then
		setFrameColor(LastSelectedFrame, BG_COLOR)
	end
	LastSelectedFrame = selectedFrame
	LastSelectedPlayer = selectedPlayer
	setFrameColor(selectedFrame, Settings.SelectedColor)
	ScrollList.ScrollingEnabled = false

	local popupFrame = playerDropDown:CreatePopup(selectedPlayer)
	local y = selectedFrame.Position.Y.Offset - ScrollList.CanvasPosition.Y
	popupFrame.Position = UDim2.new(1, 1, 0, y)
	popupFrame.Parent = PopupClipFrame
	popupFrame:TweenPosition(UDim2.new(0, 0, 0, y), Enum.EasingDirection.InOut, Enum.EasingStyle.Quad, Settings.TweenTime, true)
end

local function findPlayerEntry(player)
	for _, entry in PlayerEntries do
		if entry.Player == player then
			return entry
		end
	end
	return nil
end

local function onFriendshipChanged(otherPlayer, newFriendStatus)
	local entry = findPlayerEntry(otherPlayer)
	local bgFrame = entry and entry.Frame:FindFirstChild("BGFrame")
	if bgFrame then
		updateSocialIcon(getFriendStatusIcon(newFriendStatus), bgFrame)
	end
end

local function setStatText(frame, stats)
	for statName, statValue in stats do
		local statFrame = frame:FindFirstChild(statName)
		local statText = statFrame and statFrame:FindFirstChild("StatText")
		if statText then
			statText.Text = formatStatString(tostring(statValue))
		end
	end
end

local function updateAllTeamScores()
	local teamScores = {}
	for _, playerEntry in PlayerEntries do
		local player = playerEntry.Player
		local leaderstats = player:FindFirstChild("leaderstats")
		local team = getPlayerTeamKey(player)
		if team ~= "Neutral" then
			local isValidColor = false
			for _, teamEntry in TeamEntries do
				if team == tostring(teamEntry.Team.TeamColor) then
					isValidColor = true
					break
				end
			end
			if not isValidColor then
				team = "Neutral"
			end
		end
		teamScores[team] = teamScores[team] or {}
		if leaderstats then
			for _, stat in GameStats do
				local statObject = leaderstats:FindFirstChild(stat.Name)
				if statObject and not statObject:IsA("StringValue") then
					teamScores[team][stat.Name] = (teamScores[team][stat.Name] or 0) + getScoreValue(statObject)
				end
			end
		end
	end

	for _, teamEntry in TeamEntries do
		local frame = teamEntry.Frame
		local stats = teamScores[tostring(teamEntry.Team.TeamColor)]
		if stats then
			setStatText(frame, stats)
		else
			for _, childFrame in frame:GetChildren() do
				local statText = childFrame:FindFirstChild("StatText")
				if statText then
					statText.Text = ""
				end
			end
		end
	end
	if NeutralTeam then
		local stats = teamScores.Neutral
		NeutralTeam.Frame.Visible = stats ~= nil
		if stats then
			setStatText(NeutralTeam.Frame, stats)
		end
	end
end

local function updateTeamEntry(entry)
	local frame = entry.Frame
	local color = entry.Team.TeamColor.Color
	local offset = NAME_ENTRY_SIZE_X
	for _, stat in GameStats do
		local statFrame = frame:FindFirstChild(stat.Name)
		if not statFrame then
			statFrame = createStatFrame(offset, frame, stat.Name)
			statFrame.BackgroundColor3 = color
			createStatText(statFrame, "", false, true)
		end
		statFrame.Position = UDim2.new(0, offset + TILE_SPACING, 0, 0)
		offset += statFrame.Size.X.Offset + TILE_SPACING
	end
end

local function updatePrimaryStats(statName)
	for _, entry in PlayerEntries do
		local leaderstats = entry.Player:FindFirstChild("leaderstats")
		local statObject = leaderstats and leaderstats:FindFirstChild(statName)
		entry.PrimaryStat = if statObject then getScoreValue(statObject) else nil
	end
end

local function initializeStatText(stat, statObject, entry, statFrame, isTopStat)
	local statValue = getScoreValue(statObject)
	if statObject.Name == GameStats[1].Name then
		entry.PrimaryStat = statValue
	end
	local statText = createStatText(statFrame, formatStatString(tostring(statValue)), isTopStat)
	if entry.Player == Player then
		stat.Text = statText.Text
	end

	statObject.Changed:Connect(function()
		local scoreValue = getScoreValue(statObject)
		statText.Text = formatStatString(tostring(scoreValue))
		if GameStats[1] and statObject.Name == GameStats[1].Name then
			entry.PrimaryStat = scoreValue
		end
		if entry.Player == Player then
			stat.Text = statText.Text
			statChanged:Fire(stat.Name, stat.Text)
		end
		updateAllTeamScores()
		setEntryPositions()
	end)
	statObject.ChildAdded:Connect(function(child)
		if child.Name == "IsPrimary" then
			GameStats[1].IsPrimary = false
			stat.IsPrimary = true
			updatePrimaryStats(stat.Name)
			updateLeaderstatFrames()
		end
	end)
end

updateLeaderstatFrames = function()
	table.sort(GameStats, sortLeaderStats)
	if #TeamEntries > 0 then
		for _, entry in TeamEntries do
			updateTeamEntry(entry)
		end
		if NeutralTeam then
			updateTeamEntry(NeutralTeam)
		end
	end

	for _, entry in PlayerEntries do
		local mainFrame = entry.Frame
		local offset = NAME_ENTRY_SIZE_X
		local leaderstats = entry.Player:FindFirstChild("leaderstats")

		for _, stat in GameStats do
			local statObject = leaderstats and leaderstats:FindFirstChild(stat.Name)
			local statFrame = mainFrame:FindFirstChild(stat.Name)
			if not statFrame then
				statFrame = createStatFrame(offset, mainFrame, stat.Name)
				if statObject then
					initializeStatText(stat, statObject, entry, statFrame)
				end
			elseif statObject and not statFrame:FindFirstChild("StatText") then
				initializeStatText(stat, statObject, entry, statFrame)
			end
			statFrame.Position = UDim2.new(0, offset + TILE_SPACING, 0, 0)
			offset += statFrame.Size.X.Offset + TILE_SPACING
		end

		Container.Position = UDim2.new(1, -offset, 0, 2)
		Container.Size = UDim2.new(0, offset, 0.5, 0)
	end
	updateAllTeamScores()
	setEntryPositions()
	leaderstatsChanged:Fire(GameStats)
end

local function addNewStats(leaderstats)
	for _, stat in leaderstats:GetChildren() do
		if isValidStat(stat) and #GameStats < Settings.MaxLeaderstats then
			local gameHasStat = false
			for _, gameStat in GameStats do
				if stat.Name == gameStat.Name then
					gameHasStat = true
					break
				end
			end
			if not gameHasStat then
				local priority = stat:FindFirstChild("Priority")
				table.insert(GameStats, {
					Name = stat.Name,
					Text = "-",
					Priority = if priority and priority:IsA("ValueBase") then tonumber((priority :: any).Value) or 0 else 0,
					IsPrimary = stat:FindFirstChild("IsPrimary") ~= nil,
					AddId = StatAddId,
				})
				StatAddId += 1
				table.sort(GameStats, sortLeaderStats)
				if #GameStats == 1 then
					setScrollListSize()
					setEntryPositions()
				end
			end
		end
	end
end

local function removeStatFrameFromEntry(stat, frame)
	local statFrame = frame:FindFirstChild(stat.Name)
	if statFrame then
		statFrame:Destroy()
	end
end

local function doesStatExist(stat)
	for _, entry in PlayerEntries do
		local leaderstats = entry.Player:FindFirstChild("leaderstats")
		if leaderstats and leaderstats:FindFirstChild(stat.Name) then
			return true
		end
	end
	return false
end

local function onStatRemoved(oldStat, entry)
	if not isValidStat(oldStat) then
		return
	end
	removeStatFrameFromEntry(oldStat, entry.Frame)

	local toRemove = nil
	for index, stat in GameStats do
		if stat.Name == oldStat.Name then
			toRemove = index
			break
		end
	end

	if doesStatExist(oldStat) then
		if toRemove and entry.Player == Player then
			GameStats[toRemove].Text = "-"
			statChanged:Fire(GameStats[toRemove].Name, GameStats[toRemove].Text)
		end
	else
		for _, playerEntry in PlayerEntries do
			removeStatFrameFromEntry(oldStat, playerEntry.Frame)
		end
		for _, teamEntry in TeamEntries do
			removeStatFrameFromEntry(oldStat, teamEntry.Frame)
		end
		if toRemove then
			table.remove(GameStats, toRemove)
			table.sort(GameStats, sortLeaderStats)
		end
	end
	if GameStats[1] then
		updatePrimaryStats(GameStats[1].Name)
	end
	updateLeaderstatFrames()
end

local function onStatAdded(leaderstats, entry)
	leaderstats.ChildAdded:Connect(function(newStat)
		if isValidStat(newStat) then
			addNewStats(leaderstats)
			updateLeaderstatFrames()
		end
	end)
	leaderstats.ChildRemoved:Connect(function(child)
		onStatRemoved(child, entry)
	end)
	addNewStats(leaderstats)
	updateLeaderstatFrames()
end

local function setLeaderStats(entry)
	local player = entry.Player
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		onStatAdded(leaderstats, entry)
	end

	local function watchChildName(child)
		child:GetPropertyChangedSignal("Name"):Connect(function()
			if child.Name == "leaderstats" then
				onStatAdded(child, entry)
			end
		end)
	end

	player.ChildAdded:Connect(function(child)
		if child.Name == "leaderstats" then
			onStatAdded(child, entry)
		end
		watchChildName(child)
	end)
	for _, child in player:GetChildren() do
		watchChildName(child)
	end

	player.ChildRemoved:Connect(function(child)
		if child.Name == "leaderstats" then
			for _, stat in child:GetChildren() do
				onStatRemoved(stat, entry)
			end
			updateLeaderstatFrames()
		end
	end)
end

local function createPlayerEntry(player)
	local containerFrame, entryFrame = createEntryFrame(player.Name, PLAYER_ENTRY_SIZE_Y)
	entryFrame.Active = true
	entryFrame.MouseButton1Click:Connect(function()
		onEntryFrameSelected(containerFrame, player)
	end)

	local currentXOffset = 1
	local membershipIconImage = getMembershipIcon(player)
	local membershipIcon = createImageIcon(membershipIconImage, "MembershipIcon", currentXOffset, entryFrame)
	currentXOffset += membershipIcon.Size.X.Offset + 2

	task.spawn(function()
		if game.CreatorType == Enum.CreatorType.Group then
			local ok, isOwner = pcall(function()
				return player:GetRankInGroup(game.CreatorId) == 255
			end)
			if ok and isOwner then
				membershipIcon.Image = PLACE_OWNER_ICON
			end
		end
		local iconImage = getCustomPlayerIcon(player)
		if iconImage then
			membershipIcon.Image = iconImage
		end
	end)

	local playerName = createEntryNameText("PlayerName", player.Name,
		UDim2.new(0.01, currentXOffset, 0, 0),
		UDim2.new(-0.01, entryFrame.Size.X.Offset - currentXOffset, 1, 0))
	playerName.Parent = entryFrame

	return {
		Player = player,
		Frame = containerFrame,
	}
end

local function createTeamEntry(team)
	local containerFrame, entryFrame = createEntryFrame(team.Name, TEAM_ENTRY_SIZE_Y)
	entryFrame.Selectable = false
	entryFrame.BackgroundColor3 = team.TeamColor.Color

	local teamName = createEntryNameText("TeamName", team.Name,
		UDim2.new(0.01, 1, 0, 0),
		UDim2.new(-0.01, entryFrame.AbsoluteSize.X, 1, 0))
	teamName.Parent = entryFrame

	team:GetPropertyChangedSignal("Name"):Connect(function()
		teamName.Text = team.Name
	end)
	team:GetPropertyChangedSignal("TeamColor"):Connect(function()
		for _, childFrame in containerFrame:GetChildren() do
			if childFrame:IsA("GuiObject") then
				childFrame.BackgroundColor3 = team.TeamColor.Color
			end
		end
		setTeamEntryPositions()
		updateAllTeamScores()
		setEntryPositions()
		setScrollListSize()
	end)

	return {
		Team = team,
		TeamScore = 0,
		Frame = containerFrame,
	}
end

local function createNeutralTeam()
	if NeutralTeam then
		return
	end
	local team = Instance.new("Team")
	team.Name = "Neutral"
	team.TeamColor = BrickColor.new("White")
	NeutralTeam = createTeamEntry(team)
	NeutralTeam.Frame.Parent = ScrollList
end

local function onTeamChanged()
	if #TeamEntries > 0 then
		setTeamEntryPositions()
		updateAllTeamScores()
		setEntryPositions()
		setScrollListSize()
	end
end

local function insertPlayerEntry(player)
	local entry = createPlayerEntry(player)
	setLeaderStats(entry)
	entry.Frame.Parent = ScrollList
	table.insert(PlayerEntries, entry)
	setScrollListSize()
	updateLeaderstatFrames()

	player:GetPropertyChangedSignal("Neutral"):Connect(onTeamChanged)
	player:GetPropertyChangedSignal("TeamColor"):Connect(onTeamChanged)

	onFriendshipChanged(player, PlayerDropDown.getFriendStatus(player))
	task.spawn(PlayerDropDown.refreshFriendAsync, player)
end

local function removePlayerEntry(player)
	for index, entry in PlayerEntries do
		if entry.Player == player then
			entry.Frame:Destroy()
			table.remove(PlayerEntries, index)
			break
		end
	end
	updateAllTeamScores()
	setEntryPositions()
	setScrollListSize()
end

local function onTeamAdded(team)
	for index, entry in TeamEntries do
		if entry.Team.TeamColor == team.TeamColor then
			entry.Frame:Destroy()
			table.remove(TeamEntries, index)
			break
		end
	end
	local entry = createTeamEntry(team)
	entry.Id = TeamAddId
	TeamAddId += 1
	createNeutralTeam()
	table.insert(TeamEntries, entry)
	table.sort(TeamEntries, sortTeams)
	setTeamEntryPositions()
	updateLeaderstatFrames()
	setScrollListSize()
	entry.Frame.Parent = ScrollList
end

local function onTeamRemoved(removedTeam)
	for index, entry in TeamEntries do
		if entry.Team.Name == removedTeam.Name then
			entry.Frame:Destroy()
			table.remove(TeamEntries, index)
			break
		end
	end
	if #TeamEntries == 0 and NeutralTeam then
		NeutralTeam.Frame:Destroy()
		NeutralTeam.Team:Destroy()
		NeutralTeam = nil
		IsShowingNeutralFrame = false
	end
	setEntryPositions()
	updateLeaderstatFrames()
	setScrollListSize()
end

local function resizePlayerList()
	setScrollListSize()
	local maxCanvasPosition = ScrollList.CanvasSize.Y.Offset - ScrollList.Size.Y.Offset
	if maxCanvasPosition >= 0 and ScrollList.CanvasPosition.Y > maxCanvasPosition then
		ScrollList.CanvasPosition = Vector2.new(0, maxCanvasPosition)
	end
end

local function onBlockStatusChanged(userId)
	for _, entry in PlayerEntries do
		if entry.Player.UserId == userId then
			local icon = entry.Frame.BGFrame:FindFirstChild("MembershipIcon")
			if icon then
				icon.Image = getCustomPlayerIcon(entry.Player) or getMembershipIcon(entry.Player)
			end
			return
		end
	end
end

local function closeList(_, inputState)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	isOpen = false
	Container.Visible = false
	ContextActionService:UnbindAction("RewindPlayerListClose")
	ContextActionService:UnbindAction("RewindPlayerListStop")
	GuiService.SelectedObject = nil
	return Enum.ContextActionResult.Sink
end

local function isUsingGamepad()
	local lastInputType = UserInputService:GetLastInputType()
	return lastInputType == Enum.UserInputType.Gamepad1 or lastInputType == Enum.UserInputType.Gamepad2
		or lastInputType == Enum.UserInputType.Gamepad3 or lastInputType == Enum.UserInputType.Gamepad4
end

local function setVisible(state)
	Container.Visible = state
	local gamepad = isUsingGamepad()
	if state then
		if gamepad then
			local firstEntry = ScrollList:GetChildren()[1]
			local button = firstEntry and firstEntry:FindFirstChildOfClass("TextButton")
			if button then
				GuiService.SelectedObject = button
			end
			ContextActionService:BindAction("RewindPlayerListStop", function()
				return Enum.ContextActionResult.Sink
			end, false, Enum.UserInputType.Gamepad1)
			ContextActionService:BindAction("RewindPlayerListClose", closeList, false, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonStart)
		end
	else
		ContextActionService:UnbindAction("RewindPlayerListClose")
		ContextActionService:UnbindAction("RewindPlayerListStop")
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(Container) then
			GuiService.SelectedObject = nil
		end
	end
end

function PlayerList.toggle()
	if not Container or isSmallScreenDevice() then
		return
	end
	isOpen = not isOpen
	setVisible(isOpen)
end

function PlayerList.isOpen()
	return isOpen
end

function PlayerList.getStats()
	return GameStats
end

local function createGui()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RewindPlayerList"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 5

	RobloxGui = Instance.new("Frame")
	RobloxGui.Name = "RobloxGui"
	RobloxGui.BackgroundTransparency = 1
	RobloxGui.Position = UDim2.new(0, 0, 0, Settings.TopbarThickness)
	RobloxGui.Size = UDim2.new(1, 0, 1, -Settings.TopbarThickness)
	RobloxGui.Parent = screenGui

	Container = Instance.new("Frame")
	Container.Name = "PlayerListContainer"
	Container.Size = UDim2.new(0, 165, 0.5, 0)
	Container.Position = UDim2.new(1, -167, 0, 2)
	Container.BackgroundTransparency = 1
	Container.Visible = false
	Container.Parent = RobloxGui

	local noSelectionObject = Instance.new("Frame")
	noSelectionObject.BackgroundTransparency = 1
	noSelectionObject.BorderSizePixel = 0

	ScrollList = Instance.new("ScrollingFrame")
	ScrollList.Name = "ScrollList"
	ScrollList.Size = UDim2.new(1, -1, 0, 0)
	ScrollList.BackgroundTransparency = 1
	ScrollList.BackgroundColor3 = Color3.new()
	ScrollList.BorderSizePixel = 0
	ScrollList.CanvasSize = UDim2.new(0, 0, 0, 0)
	ScrollList.ScrollBarThickness = 6
	ScrollList.BottomImage = "rbxasset://textures/ui/scroll-bottom.png"
	ScrollList.MidImage = "rbxasset://textures/ui/scroll-middle.png"
	ScrollList.TopImage = "rbxasset://textures/ui/scroll-top.png"
	ScrollList.SelectionImageObject = noSelectionObject
	ScrollList.Selectable = false
	ScrollList.Parent = Container

	PopupClipFrame = Instance.new("Frame")
	PopupClipFrame.Name = "PopupClipFrame"
	PopupClipFrame.Size = UDim2.new(0, 150, 1.5, 0)
	PopupClipFrame.Position = UDim2.new(0, -150 - ENTRY_PAD, 0, 0)
	PopupClipFrame.BackgroundTransparency = 1
	PopupClipFrame.ClipsDescendants = true
	PopupClipFrame.Parent = Container

	screenGui.Parent = Player:WaitForChild("PlayerGui")
end

local function initializeTeams()
	local teams = game:GetService("Teams")
	for _, team in teams:GetTeams() do
		onTeamAdded(team)
	end
	teams.ChildAdded:Connect(function(team)
		if team:IsA("Team") then
			onTeamAdded(team)
		end
	end)
	teams.ChildRemoved:Connect(function(team)
		if team:IsA("Team") then
			onTeamRemoved(team)
		end
	end)
end

function PlayerList.start()
	task.spawn(Util.setCoreGuiEnabled, Enum.CoreGuiType.PlayerList, false)
	PlayerDropDown.start()
	createGui()

	playerDropDown = PlayerDropDown.create()
	playerDropDown.HiddenSignal:Connect(popupHidden)
	PlayerDropDown.FriendStatusChanged:Connect(onFriendshipChanged)
	PlayerDropDown.BlockStatusChanged:Connect(onBlockStatusChanged)

	RobloxGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.spawn(resizePlayerList)
	end)

	UserInputService.InputBegan:Connect(function(inputObject, isProcessed)
		if isProcessed then
			return
		end
		local inputType = inputObject.UserInputType
		local isClick = inputType == Enum.UserInputType.MouseButton1
			or (inputType == Enum.UserInputType.Touch and inputObject.UserInputState == Enum.UserInputState.Begin)
		if isClick and LastSelectedFrame then
			playerDropDown:Hide()
		end
	end)

	Players.PlayerAdded:Connect(insertPlayerEntry)
	for _, player in Players:GetPlayers() do
		insertPlayerEntry(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if LastSelectedPlayer == player then
			playerDropDown:Hide()
		end
		removePlayerEntry(player)
	end)

	initializeTeams()

	if isSmallScreenDevice() then
		Container.Visible = false
	else
		setVisible(isOpen)
	end

	ContextActionService:BindAction("RewindPlayerListToggle", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			PlayerList.toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Settings.ToggleKey)

	resizePlayerList()
end

return PlayerList
