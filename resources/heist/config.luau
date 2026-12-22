-- Heist tuning. Loaded by both server.luau and client.luau.
-- Edit values, then `restart heist` in the server console.

HEIST_CONFIG = {
	-- Crew
	max_crew = 4,
	min_crew = 1, -- solo allowed; pot scales down
	invite_seconds = 120,
	lobby_timeout_seconds = 900,

	-- Distances, metres
	start_radius = 60, -- whole crew must be this close to the entrance to start
	entrance_radius = 4, -- press E here to start
	vault_radius = 7, -- stand here to breach and loot
	default_escape_radius = 250,

	-- Phase limits, seconds
	breach_timeout_seconds = 240,
	escape_timeout_seconds = 600,
	evade_seconds = 15,

	-- Behaviour
	free_roam_only = true, -- story-mode joins are kicked with a reason
	announce_to_server = true, -- everyone hears a robbery started
	friendly_fire = false, -- crew cannot hurt crew
	getaway_car = true, -- spawn a getaway car at the entrance on start
	getaway_car_model = "3d45e1e69ec09232", -- stock "tulip"
	xp_per_heist = true,

	roles = { "hacker", "gunman", "driver", "lookout" },

	tiers = {
		small = {
			label = "Small bank",
			base_pot = 30000,
			per_extra_member = 12000,
			breach_seconds = 18,
			loot_seconds = 45,
			wanted_breach = 3,
			wanted_escape = 4,
			cooldown_seconds = 900,
			xp = 500,
		},
		medium = {
			label = "Medium bank",
			base_pot = 65000,
			per_extra_member = 25000,
			breach_seconds = 28,
			loot_seconds = 60,
			wanted_breach = 4,
			wanted_escape = 5,
			cooldown_seconds = 1500,
			xp = 1000,
		},
		large = {
			label = "Large bank",
			base_pot = 120000,
			per_extra_member = 45000,
			breach_seconds = 40,
			loot_seconds = 75,
			wanted_breach = 5,
			wanted_escape = 5,
			cooldown_seconds = 2400,
			xp = 1800,
		},
	},
}
