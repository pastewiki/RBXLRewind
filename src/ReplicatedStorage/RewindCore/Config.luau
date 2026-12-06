local Config = {}

Config.PaceAt60FPS = false
Config.DisableFreecam = true

Config.Server = {
	WalkSpeed = 16,
	JumpPower = 50,
	MaxSlopeAngle = 89,
	Gravity = 196.2,
	RespawnTime = 5,
	BreakJointsOnDeath = true,
	AutoJump = true,
}

Config.Character = {
	SteepSlopeClimb = true,
	MaxSlopeAngle = 89,
	SnappyAirControl = true,
	AirStopOnRelease = true,
	ClassicTrussClimb = true,
	ClimbSpeedRatio = 0.7,
	DisableRagdollState = true,
}

Config.Controls = {
	HoldToRejump = true,
	GamepadDeadzone = 0.2,
}

Config.Camera = {
	ZoomStyle = "Early2018",
	DefaultZoom = 12.5,
	DefaultAngle = 25,
	MinPitch = math.rad(-80),
	MaxPitch = math.rad(80),
	WheelZoomScale = 1.4,
	KeyZoomScale = 5,
	FirstPersonZoom = 2,
	MinRenderZoom = 0.5,
	LateZoomStiffness = 4.5,
	LateZoomAcceleration = 0.0375,
	LateZoomWheelStep = 1.5,
	LateFirstPersonZoom = 1,
	MouseSensitivity = Vector2.new(math.pi * 4, math.pi * 1.9),
	MouseReferenceSize = Vector2.new(1920, 1200),
	SensitivityMultiplier = 1,
	UseRobloxSensitivitySetting = false,
	KeyRotateSpeed = 120,
	MaxRotateDelta = 0.1,
	ThumbstickDeadzone = 0.2,
	GamepadCurveK = 0.35,
	GamepadCurveLowerK = 0.8,
	GamepadCurveDeadzone = 0.1,
	GamepadMaxSpeed = 6,
	GamepadRampSeconds = 0.7,
	GamepadYSensitivity = 0.65,
	UseRobloxGamepadSensitivity = true,
	GamepadZoomToggleEnabled = true,
	GamepadZoomOutDistance = 10,
	ShiftLockEnabled = true,
	ShiftLockOffset = 1.75,
	ShowShiftLockButton = true,
	ShiftLockOffIcon = "rbxasset://textures/ui/mouseLock_off.png",
	ShiftLockOnIcon = "rbxasset://textures/ui/mouseLock_on.png",
	MouseLockIcon = "rbxasset://textures/MouseLockedCursor.png",
	HeadOffset = Vector3.new(0, 1.5, 0),
	R15HeadOffset = Vector3.new(0, 2, 0),
	SeatOffset = Vector3.new(0, 5, 0),
	PopperEnabled = true,
	PopRestoreRate = 0.3,
	TransparencyEnabled = true,
	MaxTransparencyTweenRate = 2.8,
}

Config.Cursor = {
	Enabled = true,
	DefaultIcon = "rbxasset://textures/ArrowFarCursor.png",
	ClickableIcon = "rbxasset://textures/ArrowCursor.png",
	RayLength = 1000,
}

Config.Health = {
	TopbarThickness = 36,
	ContainerWidth = 170,
	ColumnWidth = 75,
	NameLeaderboardSepWidth = 2,
	FontColor = Color3.new(1, 1, 1),
	BackgroundColor = Color3.fromRGB(228, 236, 246),
	RedColor = Color3.fromRGB(255, 28, 0),
	YellowColor = Color3.fromRGB(250, 235, 0),
	GreenColor = Color3.fromRGB(27, 252, 107),
	HurtOverlayThreshold = 0.05,
	HurtOverlayImage = "rbxassetid://34854607",
}

Config.PlayerList = {
	ToggleKey = Enum.KeyCode.Tab,
	TopbarThickness = 36,
	NameEntrySizeX = 170,
	StatEntrySizeX = 75,
	PlayerEntrySizeY = 24,
	TeamEntrySizeY = 18,
	EntryPad = 2,
	TileSpacing = 2,
	MaxLeaderstats = 4,
	MaxStatLength = 12,
	TweenTime = 0.15,
	BackgroundTransparency = 0.5,
	BackgroundColor = Color3.fromRGB(31, 31, 31),
	TopBackgroundColor = Color3.fromRGB(106, 106, 106),
	SelectedColor = Color3.new(0, 1, 1),
	TextColor = Color3.new(1, 1, 243 / 255),
	TextStrokeColor = Color3.fromRGB(34, 34, 34),
	TextStrokeTransparency = 0.75,
	DropDownEnabled = true,
}

return Config
