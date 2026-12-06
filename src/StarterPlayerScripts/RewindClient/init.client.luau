local MODULE_ORDER = { "Freecam", "Controls", "Camera", "Character", "Health", "PlayerList" }

for _, name in MODULE_ORDER do
	local module = require(script:WaitForChild(name))
	task.spawn(module.start)
end
