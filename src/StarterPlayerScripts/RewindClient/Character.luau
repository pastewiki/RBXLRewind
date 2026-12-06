local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("RewindCore"):WaitForChild("Config"))

local Settings = Config.Character

local player = Players.LocalPlayer

local Character = {}

local function isAirborne(state)
	return state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
end

local function setupCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	if Settings.SteepSlopeClimb then
		humanoid.MaxSlopeAngle = Settings.MaxSlopeAngle
	end
	if Settings.DisableRagdollState then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	end

	local connection
	connection = RunService.PreSimulation:Connect(function()
		if not character.Parent or humanoid.Health <= 0 then
			connection:Disconnect()
			return
		end

		local state = humanoid:GetState()
		local velocity = root.AssemblyLinearVelocity
		local moveDirection = humanoid.MoveDirection
		local moving = moveDirection.Magnitude > 0.01

		if Settings.SnappyAirControl and isAirborne(state) then
			if moving or Settings.AirStopOnRelease then
				local target = moveDirection * humanoid.WalkSpeed
				root.AssemblyLinearVelocity = Vector3.new(target.X, velocity.Y, target.Z)
			end
		elseif Settings.ClassicTrussClimb and state == Enum.HumanoidStateType.Climbing and moving then
			local facing = moveDirection:Dot(root.CFrame.LookVector)
			local climbSpeed = humanoid.WalkSpeed * Settings.ClimbSpeedRatio
			if facing > 0.1 then
				root.AssemblyLinearVelocity = Vector3.new(velocity.X, climbSpeed, velocity.Z)
			elseif facing < -0.1 then
				root.AssemblyLinearVelocity = Vector3.new(velocity.X, -climbSpeed, velocity.Z)
			end
		end
	end)
end

function Character.start()
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
end

return Character
