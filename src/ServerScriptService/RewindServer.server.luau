local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local Settings = Config.Server

local function applyWorldSettings()
	workspace.Gravity = Settings.Gravity
	Players.RespawnTime = Settings.RespawnTime
	StarterPlayer.CharacterWalkSpeed = Settings.WalkSpeed
	StarterPlayer.CharacterUseJumpPower = true
	StarterPlayer.CharacterJumpPower = Settings.JumpPower
	StarterPlayer.CharacterMaxSlopeAngle = Settings.MaxSlopeAngle
	StarterPlayer.CharacterBreakJointsOnDeath = Settings.BreakJointsOnDeath
	StarterPlayer.AutoJumpEnabled = Settings.AutoJump
end

local function onCharacterAdded(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.WalkSpeed = Settings.WalkSpeed
	humanoid.UseJumpPower = true
	humanoid.JumpPower = Settings.JumpPower
	humanoid.MaxSlopeAngle = Settings.MaxSlopeAngle
	humanoid.BreakJointsOnDeath = Settings.BreakJointsOnDeath
	humanoid.RequiresNeck = true
end

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

applyWorldSettings()
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
