--!nonstrict
-- Running Speed: scales the hero's ground speed while he moves on foot.
--
-- The hook is set_planar_velocity(angle), the function that turns the hero's current ground speed into the planar velocity of
-- the tick: read the current speed -> multiply it -> call the original(angle) -> restore the current speed. The original
-- trigonometry and collision code therefore run with the higher speed, and the next tick starts from the normal base value.
-- Every value is range-checked before a write; an unexpected value leaves the game untouched. If the speed cannot be restored
-- after the original ran, Running Speed switches itself off instead of scaling the next tick on top of the old value.
-- Multipliers: x1.0, x1.5, x2.0.

local M = {}

local CURRENT_SPEED_ADDR = 0x13F4E4
local MAX_SPEED = 1.0 -- units per tick; normal running is about 0.114, x2 is still well below 1

M.STEPS = { 1.0, 1.5, 2.0 }

local function plausible(v)
	return type(v) == "number" and v == v and v > 0 and v <= MAX_SPEED
end

function M.setup(state)
	state.running_speed = 1.0
	state.speed_index = 1
	state.available.speed = true
end

-- Pick the previous / next multiplier and update state. Returns the new value.
function M.cycle(state, dir)
	local n = #M.STEPS
	local i = (((state.speed_index or 1) - 1 + (dir or 1)) % n) + 1
	state.speed_index = i
	state.running_speed = M.STEPS[i]
	return state.running_speed
end

-- Install the optional hook. Returns true when the hook is active, false when it is unavailable. The game is never modified
-- when the hook cannot be taken.
function M.install(state, log)
	if type(omni.hook) ~= "function" or type(omni.read) ~= "function" or type(omni.write) ~= "function" then
		log("speed: memory access / hook support is not available; the Running Speed row is disabled")
		return false
	end
	if type(omni.has) == "function" and not omni.has("rac1.player.set_planar_velocity") then
		log("speed: optional hook rac1.player.set_planar_velocity is not available; the Running Speed row is disabled")
		return false
	end

	local broken = false

	local function planar(original, angle)
		local mult = state.running_speed or 1.0
		if broken or mult == 1.0 then return original(angle) end

		local ok, raw = pcall(omni.read, "f32", CURRENT_SPEED_ADDR)
		if not ok or not plausible(raw) then return original(angle) end

		local scaled = raw * mult
		if not pcall(omni.write, "f32", CURRENT_SPEED_ADDR, scaled) then return original(angle) end

		-- The original computes the tick's planar velocity from the scaled current speed. Restore the base speed afterwards,
		-- so the next tick's easing and any further call in the same tick start from the game's own value again.
		local call_ok, result = pcall(original, angle)
		local restore_ok = pcall(omni.write, "f32", CURRENT_SPEED_ADDR, raw)
		if not restore_ok then
			restore_ok = pcall(omni.write, "f32", CURRENT_SPEED_ADDR, raw)
		end
		if not restore_ok then
			broken = true
			state.available.speed = false
			log("speed: could not restore the hero's ground speed; Running Speed switched off")
		end
		if not call_ok then error(result) end
		return result
	end

	local ok, err = pcall(omni.hook, "rac1.player.set_planar_velocity", planar)
	if not ok then
		log("speed: hook rac1.player.set_planar_velocity failed (" .. string.sub(tostring(err), 1, 100) .. "); the Running Speed row is disabled")
		return false
	end
	return true
end

return M
