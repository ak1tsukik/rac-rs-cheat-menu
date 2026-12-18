--!nonstrict
-- Fly Mode: the menu's pad handler keeps the game's controller report neutral while this is on and stores the raw sticks in
-- state.input. After each game tick this module moves a target point through the air and writes it to the hero's position.
-- Keeping the target separate from the game's gravity means the hero holds his height instead of slowly sinking.
--
-- This is not a true noclip: collisions still run inside the game, so solid walls may block or push the target. Open air, water,
-- lava, and pits are crossed by staying above them.

local M = {}

local band = bit32.band

local CROSS = 0x0040
local SQUARE = 0x0080
local L2 = 0x0001
local R2 = 0x0002

local STICK_DEAD = 0x18
local H_SPEED = 6.0       -- metres per second on the horizontal plane
local V_SPEED = 4.0       -- metres per second up / down
local TURN_RATE = 2.2     -- radians per second at a full right-stick push
local MAX_COORD = 50000

local function axis(v)
	local d = (tonumber(v) or 0x80) - 0x80
	if math.abs(d) <= STICK_DEAD then return 0 end
	return math.clamp((d - (d > 0 and STICK_DEAD or -STICK_DEAD)) / (127 - STICK_DEAD), -1, 1)
end

local function finite(v)
	return type(v) == "number" and v == v and math.abs(v) < MAX_COORD * 2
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

local function read_yaw()
	local ok, yaw = pcall(function() return omni.fields.hero.facing end)
	if ok and finite(yaw) then return yaw end
	ok, yaw = pcall(function() return omni.fields.hero.move_yaw end)
	if ok and finite(yaw) then return yaw end
	return 0
end

local function write_yaw(yaw)
	pcall(function() omni.fields.hero.facing = yaw end)
end

-- Add the fly state and read the tick rate once. main.luau calls this while the mod loads.
function M.setup(state)
	state.fly = false
	state.flight = { active = false, x = 0, y = 0, z = 0, yaw = 0 }
	local ok, tps = pcall(omni.ticks_per_second)
	state.tps = (ok and type(tps) == "number" and tps > 0) and tps or 60
end

-- Turn Fly Mode off without touching the hero's current position: normal physics takes over on the next tick.
function M.cancel(state)
	state.fly = false
	state.input.active = false
	if state.flight ~= nil then state.flight.active = false end
end

-- Load Position while flying: keep flying, but move the flight target to the loaded point.
function M.warp(state, x, y, z)
	local f = state.flight
	if not f.active then
		f.yaw = read_yaw()
		f.active = true
	end
	f.x, f.y, f.z = x, y, z
	state.load = nil
end

-- Called after the game tick. `mode`: omni.mode(). A load settle that is running is taken over by the flight target.
function M.update(state, mode)
	local f = state.flight

	if not state.fly or mode ~= "gameplay" then
		if f.active then f.active = false end
		if state.fly and mode ~= "gameplay" then
			-- Cutscene, pause, level change: never keep writing the old aerial target into another mode.
			state.fly = false
			state.input.active = false
			state.load = nil
			return "FLY MODE OFF"
		end
		return nil
	end

	if not f.active then
		local pending = state.load
		if pending ~= nil then
			f.x, f.y, f.z = pending.x, pending.y, pending.drop_z
			state.load = nil
		else
			local x, y, z = read_pos()
			if x == nil then
				state.fly = false
				return "FLY MODE UNAVAILABLE"
			end
			f.x, f.y, f.z = x, y, z
		end
		f.yaw = read_yaw()
		f.active = true
	end

	-- While the menu is open (or the close latch is active) input.active is false: hold the current target in the air.
	if state.input.active then
		local dt = 1 / (state.tps or 60)
		local rx = axis(state.input.rx)
		f.yaw = (f.yaw - rx * TURN_RATE * dt) % (2 * math.pi)

		local fwd = -axis(state.input.ly)
		local side = axis(state.input.lx)
		local mag = math.sqrt(fwd * fwd + side * side)
		if mag > 1 then
			fwd /= mag
			side /= mag
		end
		local cy, sy = math.cos(f.yaw), math.sin(f.yaw)
		f.x += (cy * fwd + sy * side) * H_SPEED * dt
		f.y += (sy * fwd - cy * side) * H_SPEED * dt

		local up = band(state.input.buttons, CROSS) ~= 0 or band(state.input.buttons, R2) ~= 0
		local down = band(state.input.buttons, SQUARE) ~= 0 or band(state.input.buttons, L2) ~= 0
		local vz = (up and 1 or 0) - (down and 1 or 0)
		f.z += vz * V_SPEED * dt

		f.x = math.clamp(f.x, -MAX_COORD, MAX_COORD)
		f.y = math.clamp(f.y, -MAX_COORD, MAX_COORD)
		f.z = math.clamp(f.z, -MAX_COORD, MAX_COORD)
	end

	if not write_pos(f.x, f.y, f.z) then
		M.cancel(state)
		return "FLY MODE UNAVAILABLE"
	end
	write_yaw(f.yaw)
	return nil
end

return M
