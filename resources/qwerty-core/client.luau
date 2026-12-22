-- Runs in every player's game. Never put secrets in client scripts:
-- every player receives a copy of this file.

net.on("qwerty-core:welcome", function(text)
	ui.notify(text, 5000)
end)
