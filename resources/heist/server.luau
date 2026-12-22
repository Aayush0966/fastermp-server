-- heist: co-op bank robberies, GTA V heist inspired.
-- Lobby -> breach the vault -> grab loot -> escape -> equal split.
-- Server authoritative: roster, distance, timers, pot and payout are
-- decided here. Client scripts only draw markers/HUD and send "E" presses.
-- Money goes through FasterMP Online (`optional = ["online"]`); if Online
-- is unavailable the share is kept as a pending payout, claimable later.

local CFG = HEIST_CONFIG

local banks = store.get("banks") or {}
local pending = store.get("pending") or {}
local lobby = nil -- one crew / heist at a time
local story_since = {}
local last_tick = now()
local serial = 0

local function save_banks()
	local ok, err = pcall(store.set, "banks", banks)
	if not ok then print("heist: could not save banks: " .. tostring(err)) end
end

local function save_pending()
	local ok, err = pcall(store.set, "pending", pending)
	if not ok then print("heist: could not save pending payouts: " .. tostring(err)) end
end

local function money(n)
	n = math.floor(n or 0)
	local s = tostring(math.abs(n))
	local out = ""
	while #s > 3 do
		out = "," .. string.sub(s, -3) .. out
		s = string.sub(s, 1, -4)
	end
	return (n < 0 and "-$" or "$") .. s .. out
end

local function slug(name)
	return string.gsub(string.lower(name), "[^%w]+", "-")
end

local function dist(a, b)
	if not a or not b then return math.huge end
	local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function pos_of(id)
	local p = player(id)
	return p and p.pos or nil
end

local function tier_of(bank)
	return CFG.tiers[bank.tier] or CFG.tiers.small
end

local function bank_by_ref(ref)
	if not ref then return nil end
	local wanted = slug(ref)
	for _, bank in ipairs(banks) do
		if bank.id == wanted or slug(bank.name) == wanted then return bank end
	end
	return nil
end

local function nearest_bank(pos, max_dist)
	local best, best_d = nil, max_dist or math.huge
	for _, bank in ipairs(banks) do
		local d = dist(pos, bank.entrance)
		if d < best_d then best, best_d = bank, d end
	end
	return best, best_d
end

local function cooldown_left(bank)
	return math.max(0, (bank.cooldown_until or 0) - os.time())
end

local function public_banks()
	local list = {}
	for _, bank in ipairs(banks) do
		table.insert(list, {
			id = bank.id,
			name = bank.name,
			tier = bank.tier,
			label = tier_of(bank).label,
			entrance = bank.entrance,
			vault = bank.vault,
			escape_radius = bank.escape_radius or CFG.default_escape_radius,
			cooldown_left = cooldown_left(bank),
		})
	end
	return list
end

local function send_banks(id)
	net.emit(id or -1, "heist:banks", public_banks())
end

local function say(id, text)
	if id == 0 then print(text) else notice(id, text) end
end

local function crew_say(text)
	if not lobby then return end
	for id in pairs(lobby.members) do say(id, text) end
end

local function server_say(text)
	for _, p in ipairs(players()) do notice(p.id, text) end
end

local function member_count()
	local n = 0
	if lobby then for _ in pairs(lobby.members) do n = n + 1 end end
	return n
end

local function alive_members()
	local list = {}
	if lobby then
		for _, m in pairs(lobby.members) do
			if m.alive then table.insert(list, m) end
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

local function crew_list_text()
	local parts = {}
	if lobby then
		local list = {}
		for _, m in pairs(lobby.members) do table.insert(list, m) end
		table.sort(list, function(a, b) return a.id < b.id end)
		for _, m in ipairs(list) do
			local state = m.alive and (m.ready and "ready" or "not ready") or "out"
			table.insert(parts, m.name .. " (" .. m.role .. ", " .. state .. ")")
		end
	end
	return table.concat(parts, "  |  ")
end

local function hud_for(m)
	if not lobby then return { visible = false } end
	local bank = bank_by_ref(lobby.bank_id)
	local tier = bank and tier_of(bank) or CFG.tiers.small
	local objective, detail, timer = "", "", nil
	if lobby.phase == "lobby" then
		objective = "Heist lobby: " .. (bank and bank.name or "?")
		detail = "Invite crew, everyone /heist ready, gather at the bank, leader presses E or /heist start."
	elseif lobby.phase == "breach" then
		objective = "Breach the vault"
		detail = "Stay at the vault. Leaving pauses the drill."
		timer = math.max(0, math.ceil(tier.breach_seconds - lobby.breach_progress))
	elseif lobby.phase == "loot" then
		objective = "Grab the loot"
		detail = "Stay in the vault to fill the pot. Leader: E or /heist finish to run early."
		timer = math.max(0, math.ceil(lobby.loot_ends_at - now()))
	elseif lobby.phase == "escape" then
		objective = "Escape"
		detail = "Every surviving crew member: get " ..
			tostring(bank and bank.escape_radius or CFG.default_escape_radius) .. "m from the bank."
		timer = math.max(0, math.ceil(lobby.escape_ends_at - now()))
	elseif lobby.phase == "evade" then
		objective = "Lose the police"
		detail = "Stay away from the bank."
		timer = math.max(0, math.ceil(CFG.evade_seconds - lobby.evade_progress))
	end
	local survivors = #alive_members()
	local share = survivors > 0 and math.floor((lobby.pot or 0) / survivors) or 0
	return {
		visible = true,
		title = (bank and bank.name or "Heist") .. " - " .. tier.label,
		objective = objective,
		detail = detail,
		pot = money(lobby.pot or 0),
		share = money(share),
		timer = timer,
		crew = crew_list_text(),
		you = m and (m.role .. (m.alive and "" or " - out")) or "",
	}
end

local function push_hud()
	if not lobby then return end
	for _, m in pairs(lobby.members) do
		net.emit(m.id, "heist:hud", hud_for(m))
	end
end

local function clear_hud(id)
	net.emit(id, "heist:hud", { visible = false })
end

local function set_wanted(id, level)
	if wanted and wanted.set then pcall(wanted.set, id, level) end
end

local function clear_wanted(id)
	if wanted and wanted.clear then pcall(wanted.clear, id) end
end

local function assign_role()
	local taken = {}
	for _, m in pairs(lobby.members) do taken[m.role] = true end
	for _, role in ipairs(CFG.roles) do
		if not taken[role] then return role end
	end
	return "gunman"
end

local function add_member(id)
	local p = player(id)
	if not p then return nil end
	local m = {
		id = id,
		key = p.key,
		name = p.name,
		role = assign_role(),
		ready = id == lobby.leader,
		alive = true,
	}
	lobby.members[id] = m
	return m
end

local function disband()
	if lobby then
		for id in pairs(lobby.members) do clear_hud(id) end
	end
	lobby = nil
end

local function pay_or_pending(m, amount, xp, why)
	if amount <= 0 and xp <= 0 then return true end
	local paid = false
	if amount > 0 then
		local ok = call("online", "pay", m.id, amount, why)
		paid = ok == true
	else
		paid = true
	end
	local xp_done = true
	if paid and xp > 0 and CFG.xp_per_heist then
		xp_done = call("online", "give_xp", m.id, xp, why) == true
	end
	if paid and xp_done then return true end
	if m.key then
		local entry = pending[m.key] or { amount = 0, xp = 0 }
		if not paid then entry.amount = entry.amount + amount end
		if not xp_done then entry.xp = entry.xp + xp end
		pending[m.key] = entry
		save_pending()
	end
	return false
end

local function claim_pending(id)
	local p = player(id)
	if not p or not p.key then return false end
	local entry = pending[p.key]
	if not entry or (entry.amount <= 0 and entry.xp <= 0) then return false end
	local m = { id = id, key = p.key, name = p.name }
	local amount, xp = entry.amount, entry.xp
	pending[p.key] = nil
	if pay_or_pending(m, amount, xp, "heist payout") then
		save_pending()
		say(id, "Heist payout claimed: " .. money(amount) .. " and " .. tostring(xp) .. " XP.")
		return true
	end
	say(id, "Payout still pending (" .. money(amount) .. "). Enable Online, then /heist claim.")
	return false
end

local function end_heist(success, reason)
	if not lobby then return end
	local bank = bank_by_ref(lobby.bank_id)
	local tier = bank and tier_of(bank) or CFG.tiers.small
	local survivors = alive_members()
	for _, m in pairs(lobby.members) do clear_wanted(m.id) end
	if bank then
		local cd = success and tier.cooldown_seconds or math.floor(tier.cooldown_seconds / 2)
		bank.cooldown_until = os.time() + cd
		save_banks()
		send_banks(-1)
	end
	if success and #survivors > 0 then
		local pot = math.floor(lobby.pot or 0)
		local share = math.floor(pot / #survivors)
		local remainder = pot - share * #survivors
		crew_say("Heist complete. Pot " .. money(pot) .. ", split equally: " ..
			money(share) .. " each for " .. tostring(#survivors) .. " survivor(s)." ..
			(remainder > 0 and (" Remainder " .. money(remainder) .. " unclaimed.") or ""))
		for _, m in ipairs(survivors) do
			if pay_or_pending(m, share, tier.xp, "bank heist: " .. (bank and bank.name or "")) then
				say(m.id, "Paid " .. money(share) .. " to your bank account, +" .. tostring(tier.xp) .. " XP.")
			else
				say(m.id, "Share " .. money(share) .. " saved as pending payout. /heist claim after Online is on.")
			end
		end
		if CFG.announce_to_server and bank then
			server_say("The crew escaped from " .. bank.name .. " with " .. money(pot) .. ".")
		end
	else
		crew_say("Heist failed: " .. tostring(reason or "crew wiped out") .. ". No payout.")
		if CFG.announce_to_server and bank then
			server_say("The robbery at " .. bank.name .. " failed.")
		end
	end
	disband()
end

local function mark_out(id, reason)
	if not lobby then return end
	local m = lobby.members[id]
	if not m or not m.alive then return end
	if lobby.phase == "lobby" then
		lobby.members[id] = nil
		clear_hud(id)
		if member_count() == 0 then
			disband()
		elseif lobby.leader == id then
			for next_id in pairs(lobby.members) do lobby.leader = next_id break end
			lobby.members[lobby.leader].ready = true
			crew_say(m.name .. " left. " .. lobby.members[lobby.leader].name .. " leads the heist now.")
		else
			crew_say(m.name .. " left the heist lobby.")
		end
		push_hud()
		return
	end
	m.alive = false
	m.ready = false
	clear_wanted(id)
	crew_say(m.name .. " is out (" .. reason .. ") and loses their share.")
	if #alive_members() == 0 then
		end_heist(false, "every crew member is out")
		return
	end
	if lobby.leader == id then
		lobby.leader = alive_members()[1].id
		crew_say(lobby.members[lobby.leader].name .. " leads the heist now.")
	end
	push_hud()
end

local function create_lobby(leader_id, bank)
	if lobby then return nil, "a heist lobby is already open" end
	if not bank then return nil, "no bank selected" end
	serial = serial + 1
	lobby = {
		id = serial,
		leader = leader_id,
		bank_id = bank.id,
		phase = "lobby",
		members = {},
		invites = {},
		created_at = now(),
		pot = 0,
		pot_max = 0,
		breach_progress = 0,
		evade_progress = 0,
	}
	local m = add_member(leader_id)
	if not m then lobby = nil return nil, "player not found" end
	crew_say("Heist lobby created for " .. bank.name .. " (" .. tier_of(bank).label ..
		"). Invite with /heist invite <player id>. Your role: " .. m.role .. ".")
	push_hud()
	return lobby
end

local function start_heist(source)
	if not lobby then return say(source, "No heist lobby. /heist create <bank> first.") end
	if lobby.phase ~= "lobby" then return say(source, "Heist already running.") end
	if source ~= lobby.leader then return say(source, "Only the heist leader can start.") end
	local bank = bank_by_ref(lobby.bank_id)
	if not bank then return say(source, "Bank no longer exists.") end
	local left = cooldown_left(bank)
	if left > 0 then
		return say(source, bank.name .. " is on cooldown for " .. tostring(math.ceil(left / 60)) .. " more minute(s).")
	end
	if member_count() < CFG.min_crew then
		return say(source, "Need at least " .. tostring(CFG.min_crew) .. " crew member(s).")
	end
	for _, m in pairs(lobby.members) do
		if not m.ready then return say(source, m.name .. " is not ready. /heist ready") end
		local d = dist(pos_of(m.id), bank.entrance)
		if d > CFG.start_radius then
			return say(source, m.name .. " is too far from " .. bank.name ..
				" (" .. tostring(math.floor(d)) .. "m). Whole crew within " ..
				tostring(CFG.start_radius) .. "m of the entrance.")
		end
	end
	local tier = tier_of(bank)
	lobby.phase = "breach"
	lobby.started_at = now()
	lobby.breach_progress = 0
	lobby.pot = 0
	lobby.pot_max = tier.base_pot + tier.per_extra_member * math.max(0, member_count() - 1)
	lobby.invites = {}
	for _, m in pairs(lobby.members) do set_wanted(m.id, tier.wanted_breach) end
	if CFG.getaway_car then
		pcall(spawn_car, lobby.leader, CFG.getaway_car_model,
			{ handoff = true, at = bank.entrance, heading = 0 })
	end
	crew_say("Heist started at " .. bank.name .. ". Breach the vault. Max pot " ..
		money(lobby.pot_max) .. ", split equally among survivors who escape.")
	if CFG.announce_to_server then
		server_say("Bank robbery in progress at " .. bank.name .. ".")
	end
	push_hud()
end

local function finish_loot(source)
	if not lobby or lobby.phase ~= "loot" then return end
	if source ~= lobby.leader then return say(source, "Only the leader can call the escape.") end
	local bank = bank_by_ref(lobby.bank_id)
	local tier = bank and tier_of(bank) or CFG.tiers.small
	lobby.phase = "escape"
	lobby.escape_ends_at = now() + CFG.escape_timeout_seconds
	lobby.evade_progress = 0
	for _, m in ipairs(alive_members()) do set_wanted(m.id, tier.wanted_escape) end
	crew_say("Loot secured: " .. money(lobby.pot) .. ". Escape " ..
		tostring(bank and bank.escape_radius or CFG.default_escape_radius) .. "m from the bank.")
	push_hud()
end

local function role_near(role, pos, radius)
	for _, m in ipairs(alive_members()) do
		if m.role == role and dist(pos_of(m.id), pos) <= radius then return true end
	end
	return false
end

local function tick()
	local t = now()
	local dt = math.min(2, math.max(0, t - last_tick))
	last_tick = t

	if CFG.free_roam_only then
		for _, p in ipairs(players()) do
			if p.zone == 1 then
				story_since[p.id] = story_since[p.id] or t
				if t - story_since[p.id] > 10 then
					story_since[p.id] = nil
					kick(p.id, "Free roam only: rejoin in Free Roam, not Story Mode.")
				end
			else
				story_since[p.id] = nil
			end
		end
	end

	if not lobby then return end

	for target, invite in pairs(lobby.invites) do
		if t > invite.expires_at then lobby.invites[target] = nil end
	end

	if lobby.phase == "lobby" then
		if t - lobby.created_at > CFG.lobby_timeout_seconds then
			crew_say("Heist lobby timed out.")
			disband()
		else
			push_hud()
		end
		return
	end

	local bank = bank_by_ref(lobby.bank_id)
	if not bank then return end_heist(false, "bank removed") end
	local tier = tier_of(bank)
	local survivors = alive_members()
	if #survivors == 0 then return end_heist(false, "every crew member is out") end

	if lobby.phase == "breach" then
		if t - lobby.started_at > CFG.breach_timeout_seconds then
			return end_heist(false, "breach took too long")
		end
		local inside = 0
		for _, m in ipairs(survivors) do
			if dist(pos_of(m.id), bank.vault) <= CFG.vault_radius then inside = inside + 1 end
		end
		if inside > 0 then
			local speed = 0.75 + 0.25 * inside
			if role_near("hacker", bank.vault, CFG.vault_radius) or #survivors == 1 then
				speed = speed * 1.25
			end
			lobby.breach_progress = lobby.breach_progress + dt * speed
			if lobby.breach_progress >= tier.breach_seconds then
				lobby.phase = "loot"
				lobby.loot_ends_at = t + tier.loot_seconds
				crew_say("Vault open. Grab the loot.")
			end
		end
	elseif lobby.phase == "loot" then
		local inside = 0
		for _, m in ipairs(survivors) do
			if dist(pos_of(m.id), bank.vault) <= CFG.vault_radius then inside = inside + 1 end
		end
		if inside > 0 and lobby.pot < lobby.pot_max then
			local rate = lobby.pot_max / tier.loot_seconds
			local speed = 0.7 + 0.3 * inside
			if role_near("gunman", bank.vault, CFG.vault_radius) then speed = speed * 1.1 end
			lobby.pot = math.min(lobby.pot_max, lobby.pot + rate * dt * speed)
		end
		if t >= lobby.loot_ends_at or lobby.pot >= lobby.pot_max then
			finish_loot(lobby.leader)
		end
	elseif lobby.phase == "escape" or lobby.phase == "evade" then
		if t > lobby.escape_ends_at then
			return end_heist(false, "escape took too long")
		end
		local radius = bank.escape_radius or CFG.default_escape_radius
		local all_clear = true
		for _, m in ipairs(survivors) do
			if dist(pos_of(m.id), bank.entrance) <= radius then all_clear = false end
		end
		if all_clear then
			lobby.phase = "evade"
			local speed = 1
			for _, m in ipairs(survivors) do
				local p = player(m.id)
				if m.role == "driver" and p and p.car then speed = 1.5 end
			end
			lobby.evade_progress = lobby.evade_progress + dt * speed
			if lobby.evade_progress >= CFG.evade_seconds then
				return end_heist(true)
			end
		else
			lobby.phase = "escape"
			lobby.evade_progress = 0
		end
	end

	-- Keep police pressure on during the job.
	if math.floor(t) % 5 == 0 then
		local level = lobby.phase == "breach" and tier.wanted_breach or tier.wanted_escape
		for _, m in ipairs(survivors) do set_wanted(m.id, level) end
	end
	push_hud()
end

set_interval(500, tick)

local function help_text(id)
	say(id, "Heist: /heist banks | create <bank> | invite <id> | accept | ready | role <role> | start | finish | leave | cancel | claim")
	say(id, "At a bank entrance press E to create/start. Crew max " .. tostring(CFG.max_crew) ..
		". Loot splits equally among survivors who escape.")
	if #banks == 0 then
		say(id, "No banks marked yet. Admin: stand at a vault, /heistbank create <small|medium|large> <name>, then set entrance outside.")
	end
end

register_command("heist", function(source, args)
	local verb = args[1] and string.lower(args[1]) or "help"
	if verb == "help" or verb == "status" then
		help_text(source)
		if lobby then
			local bank = bank_by_ref(lobby.bank_id)
			say(source, "Current: " .. (bank and bank.name or "?") .. ", phase " .. lobby.phase ..
				", crew " .. crew_list_text() .. ", pot " .. money(lobby.pot or 0))
		end
		return
	end
	if source == 0 then return print("heist: player command; use /heist status in game, heistbank list here.") end

	if verb == "banks" then
		if #banks == 0 then return help_text(source) end
		for _, bank in ipairs(banks) do
			local left = cooldown_left(bank)
			say(source, bank.name .. " (" .. tier_of(bank).label .. ")" ..
				(left > 0 and (" - cooldown " .. tostring(math.ceil(left / 60)) .. "m") or " - ready"))
		end
		return
	end

	if verb == "claim" then
		if not claim_pending(source) then say(source, "No pending heist payout.") end
		return
	end

	if verb == "create" then
		if lobby then return say(source, "A heist lobby is already open. /heist status") end
		local ref = table.concat(args, " ", 2)
		local bank = ref ~= "" and bank_by_ref(ref) or nearest_bank(pos_of(source), 500)
		if not bank then
			return say(source, "Bank not found. /heist banks" ..
				(#banks == 0 and " - admin must mark one first with /heistbank create." or ""))
		end
		local _, err = create_lobby(source, bank)
		if err then say(source, "Could not create lobby: " .. err) end
		return
	end

	if verb == "invite" then
		if not lobby or lobby.phase ~= "lobby" then return say(source, "Create a lobby first: /heist create <bank>") end
		if source ~= lobby.leader then return say(source, "Only the leader invites.") end
		if member_count() >= CFG.max_crew then return say(source, "Crew is full.") end
		local target = tonumber(args[2])
		local p = target and player(target)
		if not p then return say(source, "Usage: /heist invite <player id>") end
		if lobby.members[target] then return say(source, p.name .. " is already in the crew.") end
		lobby.invites[target] = { from = source, expires_at = now() + CFG.invite_seconds }
		say(target, player(source).name .. " invited you to rob " ..
			(bank_by_ref(lobby.bank_id) or {}).name .. ". /heist accept")
		return say(source, "Invited " .. p.name .. ".")
	end

	if verb == "accept" then
		if not lobby or lobby.phase ~= "lobby" then return say(source, "No open heist lobby.") end
		if not lobby.invites[source] then return say(source, "No heist invite for you.") end
		if member_count() >= CFG.max_crew then return say(source, "Crew is full.") end
		lobby.invites[source] = nil
		local m = add_member(source)
		crew_say(m.name .. " joined the crew as " .. m.role .. ". /heist ready when set.")
		return push_hud()
	end

	if verb == "decline" then
		if lobby then lobby.invites[source] = nil end
		return say(source, "Invite declined.")
	end

	if not lobby or not lobby.members[source] then
		return say(source, "You are not in a heist crew. /heist create <bank> or accept an invite.")
	end
	local me = lobby.members[source]

	if verb == "ready" then
		me.ready = true
		crew_say(me.name .. " is ready.")
	elseif verb == "unready" then
		if source ~= lobby.leader then me.ready = false end
		crew_say(me.name .. " is not ready.")
	elseif verb == "role" then
		if lobby.phase ~= "lobby" then return say(source, "Roles lock when the heist starts.") end
		local role = args[2] and string.lower(args[2])
		local valid = false
		for _, r in ipairs(CFG.roles) do if r == role then valid = true end end
		if not valid then return say(source, "Roles: " .. table.concat(CFG.roles, ", ")) end
		for _, m in pairs(lobby.members) do
			if m.role == role and m.id ~= source then m.role = me.role end
		end
		me.role = role
		crew_say(me.name .. " is now " .. role .. ".")
	elseif verb == "start" then
		return start_heist(source)
	elseif verb == "finish" then
		return finish_loot(source)
	elseif verb == "leave" then
		if lobby.phase ~= "lobby" then return say(source, "Cannot leave mid-heist; disconnecting forfeits your share.") end
		return mark_out(source, "left")
	elseif verb == "cancel" then
		if source ~= lobby.leader then return say(source, "Only the leader can cancel.") end
		if lobby.phase ~= "lobby" then return say(source, "Cannot cancel mid-heist.") end
		crew_say("Heist lobby cancelled by the leader.")
		return disband()
	else
		return help_text(source)
	end
	push_hud()
end, { help = "Co-op bank heist: create, invite, ready, start, escape, equal split",
	usage = "/heist [banks|create <bank>|invite <id>|accept|ready|role <role>|start|finish|leave|cancel|claim]" })

register_command("heistbank", function(source, args)
	local verb = args[1] and string.lower(args[1]) or "list"
	if verb == "list" then
		if #banks == 0 then return say(source, "No banks marked. Stand at a vault: /heistbank create <small|medium|large> <name>") end
		for _, bank in ipairs(banks) do
			say(source, bank.id .. " | " .. bank.name .. " | " .. bank.tier ..
				" | escape " .. tostring(bank.escape_radius or CFG.default_escape_radius) .. "m" ..
				" | cooldown " .. tostring(cooldown_left(bank)) .. "s")
		end
		return
	end
	if source == 0 then return print("heistbank: marking banks needs an admin in game at the location.") end
	local pos = pos_of(source)
	if not pos then return say(source, "Position not known yet.") end

	if verb == "create" then
		local tier = args[2] and string.lower(args[2])
		local name = table.concat(args, " ", 3)
		if not CFG.tiers[tier] or name == "" then
			return say(source, "Usage: stand at the VAULT, /heistbank create <small|medium|large> <name>")
		end
		if bank_by_ref(name) then return say(source, "A bank with that name/id already exists.") end
		local bank = {
			id = slug(name),
			name = name,
			tier = tier,
			vault = { x = pos.x, y = pos.y, z = pos.z },
			entrance = { x = pos.x, y = pos.y, z = pos.z },
			escape_radius = CFG.default_escape_radius,
			cooldown_until = 0,
		}
		table.insert(banks, bank)
		save_banks()
		send_banks(-1)
		return say(source, "Bank '" .. name .. "' created at your position (vault). " ..
			"Now stand OUTSIDE the entrance: /heistbank entrance " .. name)
	end

	local function ref_from(index)
		return table.concat(args, " ", index)
	end

	if verb == "entrance" or verb == "vault" then
		local bank = bank_by_ref(ref_from(2))
		if not bank then return say(source, "Bank not found. /heistbank list") end
		bank[verb] = { x = pos.x, y = pos.y, z = pos.z }
		save_banks()
		send_banks(-1)
		return say(source, bank.name .. " " .. verb .. " marked here.")
	end

	if verb == "escape" then
		local radius = tonumber(args[2])
		local bank = bank_by_ref(ref_from(3))
		if not bank or not radius or radius < 50 or radius > 2000 then
			return say(source, "Usage: /heistbank escape <50-2000> <bank name>")
		end
		bank.escape_radius = math.floor(radius)
		save_banks()
		send_banks(-1)
		return say(source, bank.name .. " escape radius: " .. tostring(bank.escape_radius) .. "m.")
	end

	if verb == "clearcooldown" then
		local bank = bank_by_ref(ref_from(2))
		if not bank then return say(source, "Bank not found.") end
		bank.cooldown_until = 0
		save_banks()
		send_banks(-1)
		return say(source, bank.name .. " cooldown cleared.")
	end

	if verb == "delete" then
		local bank = bank_by_ref(ref_from(2))
		if not bank then return say(source, "Bank not found.") end
		if lobby and lobby.bank_id == bank.id then return say(source, "Bank is in use by the current heist.") end
		for i, b in ipairs(banks) do
			if b.id == bank.id then table.remove(banks, i) break end
		end
		save_banks()
		send_banks(-1)
		return say(source, "Deleted bank " .. bank.name .. ".")
	end

	say(source, "Usage: /heistbank list|create <tier> <name>|entrance <name>|vault <name>|escape <m> <name>|clearcooldown <name>|delete <name>")
end, { restricted = true, help = "Admin: mark bank vault/entrance locations for heists",
	usage = "/heistbank [list|create <small|medium|large> <name>|entrance <name>|vault <name>]" })

net.limit("heist:ask_banks", 4, 10000)
net.on("heist:ask_banks", function(source)
	send_banks(source)
	if lobby and lobby.members[source] then
		net.emit(source, "heist:hud", hud_for(lobby.members[source]))
	end
end)

net.limit("heist:interact", 4, 2000)
net.on("heist:interact", function(source)
	local pos = pos_of(source)
	if not pos then return end
	if not lobby then
		local bank = nearest_bank(pos, CFG.entrance_radius + 2)
		if bank then
			local _, err = create_lobby(source, bank)
			if err then say(source, err) end
		end
		return
	end
	local bank = bank_by_ref(lobby.bank_id)
	if not bank or not lobby.members[source] then return end
	if lobby.phase == "lobby" then
		if source == lobby.leader and dist(pos, bank.entrance) <= CFG.entrance_radius + 2 then
			start_heist(source)
		else
			lobby.members[source].ready = true
			crew_say(lobby.members[source].name .. " is ready.")
			push_hud()
		end
	elseif lobby.phase == "loot" and source == lobby.leader
		and dist(pos, bank.vault) <= CFG.vault_radius + 2 then
		finish_loot(source)
	end
end)

net.on("sixm:mode", function(source, story)
	if CFG.free_roam_only and story then
		kick(source, "Free roam only: rejoin in Free Roam, not Story Mode.")
	end
end)

on("player_joined", function(p)
	send_banks(p.id)
	claim_pending(p.id)
end)

on("player_left", function(p)
	story_since[p.id] = nil
	if lobby and lobby.invites[p.id] then lobby.invites[p.id] = nil end
	if lobby and lobby.members[p.id] then mark_out(p.id, "disconnected") end
end)

on("player_died", function(p)
	if lobby and lobby.phase ~= "lobby" and lobby.members[p.id] then
		mark_out(p.id, "died")
	end
end)

on("player_busted", function(p)
	if lobby and lobby.phase ~= "lobby" and lobby.members[p.id] then
		mark_out(p.id, "busted")
	end
end)

on("impact", function(from, hit)
	if CFG.friendly_fire or not lobby or lobby.phase == "lobby" then return end
	local target = hit and hit.target or {}
	if target.player and lobby.members[from] and lobby.members[target.player]
		and from ~= target.player then
		return false
	end
end)

on("resource_stopping", function()
	save_banks()
	save_pending()
end)

print("heist: loaded, " .. tostring(#banks) .. " bank(s) marked. /heist in game, /heistbank list for admins.")
