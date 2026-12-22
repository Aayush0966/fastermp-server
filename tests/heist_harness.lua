-- Offline harness: mocks the FasterMP server API and plays two heists.
-- Run from repo root with any Lua 5.4 / Luau interpreter:
--   lua tests/heist_harness.lua
-- Or: python3 tests/run_heist_harness.py   (needs the `lupa` package)

local MOCK_NOW = 0
function now() return MOCK_NOW end

local store_data = {}
store = {
	get = function(key) return store_data[key] end,
	set = function(key, value) store_data[key] = value end,
}

local P = {
	[1] = { id = 1, name = "Alice", key = "key-alice", zone = 0, pos = { x = 0, y = 0, z = 0 } },
	[2] = { id = 2, name = "Bob", key = "key-bob", zone = 0, pos = { x = 1, y = 0, z = 0 } },
}
function player(id) return P[id] end
function players() return { P[1], P[2] } end
function notice(id, text) print("notice #" .. id .. ": " .. text) end
function is_admin(_) return true end

local kicks = {}
function kick(id, reason) kicks[id] = reason return true end
function spawn_car(_, _, _) return 99 end
wanted = { set = function(_, _) return true end, clear = function(_) return true end }

local payments = {}
function call(resource, name, id, amount, why)
	assert(resource == "online", "unexpected call resource")
	table.insert(payments, { name = name, id = id, amount = amount, why = why })
	return true
end

local commands, events, net_events, tick_fn = {}, {}, {}, nil
function register_command(name, fn, _) commands[name] = fn end
function on(name, fn) events[name] = fn end
function set_interval(_, fn) tick_fn = fn return 1 end
net = {
	on = function(name, fn) net_events[name] = fn end,
	limit = function(_, _, _) return true end,
	emit = function(_, _, _) end,
}

dofile("resources/heist/config.luau")
dofile("resources/heist/server.luau")

local function advance(seconds)
	local steps = math.floor(seconds * 2)
	for _ = 1, steps do
		MOCK_NOW = MOCK_NOW + 0.5
		tick_fn()
	end
end

local function check(cond, message)
	if not cond then error("FAIL: " .. message) end
	print("ok - " .. message)
end

local function paid(id, name)
	local total = 0
	for _, p in ipairs(payments) do
		if p.id == id and p.name == name then total = total + p.amount end
	end
	return total
end

-- Admin marks a bank: vault first, then entrance outside.
P[1].pos = { x = 100, y = 100, z = 0 }
commands.heistbank(1, { "create", "small", "Test", "Bank" })
P[1].pos = { x = 90, y = 100, z = 0 }
commands.heistbank(1, { "entrance", "Test", "Bank" })
check(store_data.banks and #store_data.banks == 1, "bank marked and saved")

-- Heist 1: two players, full pot, equal split.
P[2].pos = { x = 91, y = 100, z = 0 }
commands.heist(1, { "create", "Test", "Bank" })
commands.heist(1, { "invite", "2" })
commands.heist(2, { "accept" })
commands.heist(2, { "ready" })
commands.heist(1, { "start" })
P[1].pos = { x = 100, y = 100, z = 0 }
P[2].pos = { x = 101, y = 100, z = 0 }
advance(30) -- breach
advance(45) -- loot to full pot, auto-escape
P[1].pos = { x = 500, y = 100, z = 0 }
P[2].pos = { x = 501, y = 100, z = 0 }
advance(20) -- evade
check(paid(1, "pay") == 21000, "Alice equal share 21000, got " .. paid(1, "pay"))
check(paid(2, "pay") == 21000, "Bob equal share 21000, got " .. paid(2, "pay"))
check(paid(1, "give_xp") == 500 and paid(2, "give_xp") == 500, "both got XP")

-- Heist 2: Bob dies during escape, Alice keeps the whole pot.
commands.heistbank(1, { "clearcooldown", "Test", "Bank" })
P[1].pos = { x = 90, y = 100, z = 0 }
P[2].pos = { x = 91, y = 100, z = 0 }
commands.heist(1, { "create", "Test", "Bank" })
commands.heist(1, { "invite", "2" })
commands.heist(2, { "accept" })
commands.heist(2, { "ready" })
commands.heist(1, { "start" })
P[1].pos = { x = 100, y = 100, z = 0 }
P[2].pos = { x = 101, y = 100, z = 0 }
advance(30)
advance(10)
commands.heist(1, { "finish" })
events.player_died(P[2], {})
P[1].pos = { x = 500, y = 100, z = 0 }
advance(20)
check(paid(2, "pay") == 21000, "dead Bob got no second share")
check(paid(1, "pay") > 21000, "survivor Alice got second pot")

-- Free roam only.
net_events["sixm:mode"](2, true)
check(kicks[2] ~= nil, "story-mode join kicked")

print("ALL HEIST HARNESS CHECKS PASSED")
