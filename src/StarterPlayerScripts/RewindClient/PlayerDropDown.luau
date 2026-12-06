local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local Settings = Config.PlayerList
local POPUP_ENTRY_SIZE_Y = 24
local POPUP_TWEEN_TIME = 0.25

local LocalPlayer = Players.LocalPlayer

local PlayerDropDown = {}

local blockedUserIds = {}
local friendUserIds = {}
local blockStatusChanged = Instance.new("BindableEvent")
local friendStatusChanged = Instance.new("BindableEvent")

PlayerDropDown.BlockStatusChanged = blockStatusChanged.Event
PlayerDropDown.FriendStatusChanged = friendStatusChanged.Event

local function getCoreWithRetry(name)
	for _ = 1, 20 do
		local ok, value = pcall(StarterGui.GetCore, StarterGui, name)
		if ok and value ~= nil then
			return value
		end
		task.wait(0.5)
	end
	return nil
end

local function promptCore(name, player)
	pcall(StarterGui.SetCore, StarterGui, name, player)
end

local function setBlocked(userId, blocked)
	if (blockedUserIds[userId] == true) ~= blocked then
		blockedUserIds[userId] = if blocked then true else nil
		blockStatusChanged:Fire(userId, blocked)
	end
end

local function setFriend(player, isFriend)
	if (friendUserIds[player.UserId] == true) ~= isFriend then
		friendUserIds[player.UserId] = if isFriend then true else nil
		friendStatusChanged:Fire(player, if isFriend then Enum.FriendStatus.Friend else Enum.FriendStatus.NotFriend)
	end
end

function PlayerDropDown.isBlocked(userId)
	return blockedUserIds[userId] == true
end

function PlayerDropDown.getFriendStatus(player)
	if player == LocalPlayer then
		return Enum.FriendStatus.NotFriend
	end
	local ok, status = pcall(LocalPlayer.GetFriendStatus, LocalPlayer, player)
	if ok then
		return status
	end
	return if friendUserIds[player.UserId] then Enum.FriendStatus.Friend else Enum.FriendStatus.NotFriend
end

function PlayerDropDown.refreshFriendAsync(player)
	if player == LocalPlayer or player.UserId <= 0 then
		return
	end
	local ok, isFriend = pcall(LocalPlayer.IsFriendsWith, LocalPlayer, player.UserId)
	if ok then
		setFriend(player, isFriend == true)
	end
end

function PlayerDropDown.start()
	task.spawn(function()
		local ids = getCoreWithRetry("GetBlockedUserIds")
		if type(ids) == "table" then
			for _, userId in ids do
				setBlocked(userId, true)
			end
		end
	end)
	local function watchCoreEvent(name, callback)
		task.spawn(function()
			local event = getCoreWithRetry(name)
			if typeof(event) == "Instance" and event:IsA("BindableEvent") then
				event.Event:Connect(callback)
			end
		end)
	end
	watchCoreEvent("PlayerBlockedEvent", function(player)
		setBlocked(player.UserId, true)
	end)
	watchCoreEvent("PlayerUnblockedEvent", function(player)
		setBlocked(player.UserId, false)
	end)
	watchCoreEvent("PlayerFriendedEvent", function(player)
		setFriend(player, true)
	end)
	watchCoreEvent("PlayerUnfriendedEvent", function(player)
		setFriend(player, false)
	end)
end

function PlayerDropDown.create()
	local dropDown = {}
	dropDown.Player = nil
	dropDown.PopupFrame = nil

	local hiddenEvent = Instance.new("BindableEvent")
	dropDown.HiddenSignal = hiddenEvent.Event

	local function createPopupFrame(buttons)
		local frame = Instance.new("Frame")
		frame.Name = "PopupFrame"
		frame.Size = UDim2.new(1, 0, 0, (POPUP_ENTRY_SIZE_Y * #buttons) + (#buttons - Settings.EntryPad))
		frame.Position = UDim2.new(1, 1, 0, 0)
		frame.BackgroundTransparency = 1
		for index, button in buttons do
			local textButton = Instance.new("TextButton")
			textButton.Name = button.Name
			textButton.Size = UDim2.new(1, 0, 0, POPUP_ENTRY_SIZE_Y)
			textButton.Position = UDim2.new(0, 0, 0, (POPUP_ENTRY_SIZE_Y + Settings.EntryPad) * (index - 1))
			textButton.BackgroundTransparency = Settings.BackgroundTransparency
			textButton.BackgroundColor3 = Settings.BackgroundColor
			textButton.BorderSizePixel = 0
			textButton.Text = button.Text
			textButton.Font = Enum.Font.SourceSans
			textButton.TextSize = 14
			textButton.TextColor3 = Settings.TextColor
			textButton.TextStrokeTransparency = Settings.TextStrokeTransparency
			textButton.TextStrokeColor3 = Settings.TextStrokeColor
			textButton.AutoButtonColor = true
			textButton.Parent = frame
			textButton.MouseButton1Click:Connect(button.OnPress)
		end
		return frame
	end

	function dropDown:Hide()
		local popupFrame = dropDown.PopupFrame
		if popupFrame then
			popupFrame:TweenPosition(UDim2.new(1, 1, 0, popupFrame.Position.Y.Offset), Enum.EasingDirection.InOut,
				Enum.EasingStyle.Quad, POPUP_TWEEN_TIME, true, function()
					if dropDown.PopupFrame == popupFrame then
						dropDown.PopupFrame = nil
					end
					popupFrame:Destroy()
				end)
		end
		dropDown.Player = nil
		hiddenEvent:Fire()
	end

	local function runAndHide(promptName)
		return function()
			local player = dropDown.Player
			if player then
				promptCore(promptName, player)
				dropDown:Hide()
			end
		end
	end

	function dropDown:CreatePopup(player)
		dropDown.Player = player
		local buttons = {}
		local blocked = PlayerDropDown.isBlocked(player.UserId)

		if not blocked then
			local isFriend = PlayerDropDown.getFriendStatus(player) == Enum.FriendStatus.Friend
			table.insert(buttons, {
				Name = "FriendButton",
				Text = if isFriend then "Unfriend Player" else "Send Friend Request",
				OnPress = runAndHide(if isFriend then "PromptUnfriend" else "PromptSendFriendRequest"),
			})
		end

		table.insert(buttons, {
			Name = "BlockButton",
			Text = if blocked then "Unblock Player" else "Block Player",
			OnPress = runAndHide(if blocked then "PromptUnblockPlayer" else "PromptBlockPlayer"),
		})

		if dropDown.PopupFrame then
			dropDown.PopupFrame:Destroy()
		end
		dropDown.PopupFrame = createPopupFrame(buttons)
		return dropDown.PopupFrame
	end

	Players.PlayerRemoving:Connect(function(leavingPlayer)
		if dropDown.Player == leavingPlayer then
			dropDown:Hide()
		end
	end)

	return dropDown
end

return PlayerDropDown
