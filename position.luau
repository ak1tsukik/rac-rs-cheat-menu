--!nonstrict
-- Save Position / Load Position: one stored point per level / planet (the level id 0..18 from omni.level()), kept for the
-- running session and, when omni.save is available, per save slot. Only the hero's position is stored; collisions, gravity,
-- camera, and velocity stay the game's own.
--
-- Loading does not write the exact floor point into a running game. It writes a point a little above the floor (so gravity can
-- settle the hero and the game can leave a swimming / falling state) and keeps the hero over that spot for a short time. This
-- prevents the common "loaded while in water, pushed into a wall" case. The same lifted point is used as Fly Mode's warp target.

local M = {}

-- omni.save keys: the new per-level map and the single-point key used by version 1.0 for migration.
local STORE_KEY = "positions"
local LEGACY_KEY = "position"
local CONTAINER_VERSION = 2
local SLOT_VERSION = 1
local MAX_COORD = 1000000

-- Hero states in which Ratchet is standing, running, or walking on the ground (0 standing, 2 running, 0x73 walking). Saving an
-- airborne or scripted position would store a point with unwanted momentum or state.
local GROUND_STATES = { [0] = true, [2] = true, [0x73] = true }

-- Height above the saved floor for the initial load write, and the higher retry if the first settle attempt does not finish.
local LOAD_LIFT = 0.25
local RETRY_LIFT = 1.0
-- Fields a load may take before it is retried / reported as unsettled (about 0.8 s at 60 Hz, 1 s at 50 Hz).
local SETTLE_TICKS = 50
local NEAR = 0.6

local function finite(v)
	return type(v) == "number" and v == v and v > -MAX_COORD and v < MAX_COORD
end

local function read_level()
	local ok, level = pcall(omni.level)
	if ok and type(level) == "number" and level >= 0 then return level end
	return -1
end

local function read_hero_state()
	local ok, hs = pcall(function() return omni.fields.hero.state end)
	if ok and type(hs) == "number" then return hs end
	return nil
end

local function read_pos()
	local ok, x, y, z = pcall(function()
		local p = omni.fields.hero.position
		return p.x, p.y, p.z
	end)
	if ok and finite(x) and finite(y) and finite(z) then return x, y, z end
	return nil
end

local function write_pos(x, y, z)
	return pcall(function()
		local p = omni.fields.hero.position
		p.x = x
		p.y = y
		p.z = z
	end)
end

local function save_api()
	local ok, s = pcall(function() return omni.save end)
	if ok and type(s) == "table" and type(s.get) == "function" and type(s.set) == "function" then
		return s
	end
	return nil
end

local function valid_slot(v)
	return type(v) == "table"
		and v.version == SLOT_VERSION
		and type(v.level) == "number"
		and v.level == math.floor(v.level)
		and v.level >= 0
		and v.level <= 18
		and finite(v.x)
		and finite(v.y)
		and finite(v.z)
end

local function copy_slot(v)
	return { version = SLOT_VERSION, x = v.x, y = v.y, z = v.z, level = v.level }
end

-- Write the whole per-level map as { version = 2, slots = { ["0"] = slot, ["4"] = slot, ... } }. String keys are used
-- because omni.save tables are either string-keyed maps or lists 1..n, and level 0 does not fit a Lua list.
local function persist(positions)
	local s = save_api()
	if s == nil then return end
	local slots = {}
	for _, slot in pairs(positions or {}) do
		if valid_slot(slot) then slots[tostring(slot.level)] = copy_slot(slot) end
	end
	pcall(s.set, STORE_KEY, { version = CONTAINER_VERSION, slots = slots })
end

-- A ground check at save time. nil from raycast means the port cannot test now, which does not block saving; false means the
-- line found no floor. The hit must be close enough below the hero to be the floor he is standing on.
local function floor_below(x, y, z)
	if type(omni.raycast) ~= "function" then return true end
	local ok, hit, _, _, hz = pcall(omni.raycast, x, y, z + 0.25, x, y, z - 2.0)
	if not ok or hit == nil then return true end
	if hit == false then return false end
	return type(hz) ~= "number" or (z - hz) <= 1.5
end

-- The write point for a load: LOAD_LIFT above the saved floor, lowered when an upward ray finds a low ceiling.
local function drop_height(slot)
	local lift = LOAD_LIFT
	if type(omni.raycast) == "function" then
		local ok, hit, _, _, hz = pcall(omni.raycast, slot.x, slot.y, slot.z + 0.05, slot.x, slot.y, slot.z + 1.5)
		if ok and hit == true and type(hz) == "number" then
			local room = hz - slot.z
			if room > 0 then
				lift = math.clamp(room - 0.45, 0.05, LOAD_LIFT)
			else
				lift = 0.05
			end
		end
	end
	return slot.z + lift
end

-- Save the hero's current position. Returns (true, message) or (false, reason).
function M.save(state)
	local hero_state = read_hero_state()
	if hero_state == nil then return false, "NO PLAYER" end
	if not GROUND_STATES[hero_state] then
		return false, "LAND ON GROUND TO SAVE"
	end
	local x, y, z = read_pos()
	if x == nil then return false, "NO PLAYER" end
	local level = read_level()
	if level < 0 then return false, "NO LEVEL" end
	if not floor_below(x, y, z) then return false, "NO GROUND BELOW" end

	local slot = { version = SLOT_VERSION, x = x, y = y, z = z, level = level }
	state.positions = state.positions or {}
	state.positions[level] = slot
	state.has_saved_here = true
	persist(state.positions)
	return true, "POSITION SAVED"
end

-- Start a load. The actual position writes happen in M.update after each game field. Returns
-- (true, message, exact point {x,y,z}) or (false, reason). The exact point is what Fly Mode warps to; a normal load uses the
-- lifted point in state.load.
function M.load(state)
	local level = read_level()
	if level < 0 then return false, "NO LEVEL" end
	local positions = state.positions or {}
	local slot = positions[level]
	if slot == nil then return false, "NO SAVED POSITION" end
	if not valid_slot(slot) or slot.level ~= level then
		positions[level] = nil
		state.has_saved_here = false
		return false, "INVALID SAVED POSITION"
	end
	state.load = {
		x = slot.x,
		y = slot.y,
		ground_z = slot.z,
		drop_z = drop_height(slot),
		age = 0,
		attempt = 1,
	}
	return true, "POSITION LOADED", { x = slot.x, y = slot.y, z = slot.z }
end

-- Stop a pending load (mode change, level unload, Fly Mode taking over).
function M.cancel(state)
	state.load = nil
end

-- Called after every game tick, while a load is pending. Returns nil normally, or a feedback line when the load failed.
function M.update(state)
	local h = state.load
	if h == nil then return nil end
	h.age += 1

	local x, y, z = read_pos()
	if x == nil then
		if h.age >= SETTLE_TICKS then
			if h.attempt == 1 then
				h.attempt = 2
				h.drop_z = h.ground_z + RETRY_LIFT
				h.age = 0
				write_pos(h.x, h.y, h.drop_z)
				return nil
			end
			state.load = nil
			return "LOAD FAILED"
		end
		return nil
	end

	local hs = read_hero_state()
	local grounded = hs ~= nil and GROUND_STATES[hs] == true
	local near = math.abs(x - h.x) <= NEAR and math.abs(y - h.y) <= NEAR
	local at_height = z <= h.drop_z + 0.08 and z >= h.ground_z - 0.8
	if h.age > 1 and grounded and near and at_height then
		state.load = nil
		return nil
	end

	if h.age >= SETTLE_TICKS then
		if h.attempt == 1 then
			-- Second attempt from higher up: the game gets another chance to leave the old state and land.
			h.attempt = 2
			h.drop_z = h.ground_z + RETRY_LIFT
			h.age = 0
			write_pos(h.x, h.y, h.drop_z)
			return nil
		end
		state.load = nil
		return "LOAD UNSETTLED"
	end

	-- Far from the point (the usual load from water / a fall): put the hero at the lifted point. On later ticks keep the
	-- horizontal position pinned while letting gravity lower Z onto the floor. Z is only pulled back down if the old water
	-- state lifts the hero above the drop point.
	local far = not near or z > h.drop_z + 0.75 or z < h.ground_z - 1.0
	if h.age == 1 or far then
		write_pos(h.x, h.y, h.drop_z)
	else
		local nz = z > h.drop_z and h.drop_z or z
		if math.abs(x - h.x) > 0.001 or math.abs(y - h.y) > 0.001 or nz ~= z then
			write_pos(h.x, h.y, nz)
		end
	end
	return nil
end

-- Read all planet positions kept in the save slot (save_loaded event), migrating the single point written by version 1.0.
function M.from_store()
	local s = save_api()
	if s == nil then return {} end
	local out = {}
	local ok, v = pcall(s.get, STORE_KEY)
	if ok and type(v) == "table" and v.version == CONTAINER_VERSION and type(v.slots) == "table" then
		for _, slot in pairs(v.slots) do
			if valid_slot(slot) then out[slot.level] = copy_slot(slot) end
		end
		return out
	end
	-- Version 1.0 stored one point directly under "position".
	local ok_old, old = pcall(s.get, LEGACY_KEY)
	if ok_old and valid_slot(old) then
		out[old.level] = copy_slot(old)
		persist(out)
	end
	return out
end

-- Whether the current level has a saved point (for the Load Position row).
function M.has_current(state)
	local level = read_level()
	if level < 0 then return false end
	local positions = state.positions
	return positions ~= nil and positions[level] ~= nil
end

return M
