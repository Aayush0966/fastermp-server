-- qwerty-core: edit the text below, then `restart qwerty-core` in the
-- server console. Players receive the new scripts without rejoining.

local SERVER_NAME = "Qwerty's FasterMP"
local RULES = {
	"1. Free roam only. Story mode joins are kicked.",
	"2. No cheating, exploits or god mode.",
	"3. Bank heists: /heist. Loot splits equally among survivors who escape.",
	"4. Respect other players. Admin decision is final.",
}

on("player_joined", function(p)
	net.emit(p.id, "qwerty-core:welcome", "Welcome to " .. SERVER_NAME .. ", " .. p.name .. "!")
end)

register_command("serverinfo", function(source)
	if source == 0 then
		return print(SERVER_NAME .. ": private FasterMP server. Commands: /serverinfo, /serverrules")
	end
	notice(source, SERVER_NAME .. ": private server for friends. Commands: /serverinfo, /serverrules")
end, { help = "show server info" })

register_command("serverrules", function(source)
	for _, rule in ipairs(RULES) do
		if source == 0 then
			print(rule)
		else
			notice(source, rule)
		end
	end
end, { help = "show server rules" })
