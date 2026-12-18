--!nonstrict
-- Cheat Menu for Ratchet & Clank 1 (RAC-RS, OmniLoader).
--
-- R1 + Select opens the menu during gameplay. While it is open Ratchet receives a neutral pad (no moving, jumping, or firing).
-- D-pad selects a row; Cross (or Left / Right on a toggle) uses it; Circle or R1 + Select closes the menu. Enabled cheats stay on
-- after the menu closes. See README.md for the features and their limits.

local omni = omni

local function log(msg)
	if omni ~= nil and type(omni.log) == "function" then omni.log(msg) end
end

if omni == nil or type(omni.has) ~= "function" then
	log("this port has no OmniLoader omni table; doing nothing")
	return
end
if not omni.has("omni.draw") or type(omni.on_frame) ~= "function" or type(omni.on_pad) ~= "function" then
	log("this port cannot draw or read the gamepad through OmniLoader; doing nothing")
	return
end

local menu = require("menu")
local position = require("position")
local cheats = require("cheats")
local draw = require("draw")
local fly = require("fly")
local speed = require("speed")

local state = menu.new()
menu.SPEED_STEPS = speed.STEPS
fly.setup(state)
speed.setup(state)

local actions = {
	save = function()
		return position.save(state)
	end,
	load = function()
		local ok, msg, exact = position.load(state)
		if ok and exact ~= nil and state.fly then
			-- Load Position while flying: keep flying, but go to the loaded point (lifted just above its floor) instead of the
			-- old flight target.
			local z = state.load ~= nil and state.load.drop_z or exact.z
			fly.warp(state, exact.x, exact.y, z)
			position.cancel(state)
		end
		return ok, msg
	end,
}

state.available = cheats.install(state, log)
state.available.fly = true
state.available.speed = speed.install(state, log)

local function mode_now()
	local ok, m = pcall(omni.mode)
	if ok and type(m) == "string" then return m end
	return "unknown"
end

local pad_fails, frame_fails = 0, 0

local ok_pad, err_pad = pcall(omni.on_pad, function(port, report)
	local ok, result = pcall(menu.on_pad, state, port, report, mode_now() == "gameplay", actions)
	if ok then return result end
	pad_fails += 1
	if pad_fails <= 3 then log("pad handling failed (" .. string.sub(tostring(result), 1, 100) .. ")") end
	return nil
end)
if not ok_pad then log("omni.on_pad could not be registered (" .. string.sub(tostring(err_pad), 1, 100) .. "); doing nothing") return end

local ok_frame, err_frame = pcall(omni.on_frame, function()
	menu.on_frame(state)
	local mode = mode_now()
	if state.open and mode ~= "gameplay" then
		menu.cancel(state)
	end
	if mode ~= "gameplay" then
		position.cancel(state)
	end

	local load_msg = position.update(state)
	if load_msg ~= nil and state.open then menu.say(state, load_msg) end

	local fly_msg = fly.update(state, mode)
	if fly_msg ~= nil and state.open then menu.say(state, fly_msg) end

	state.has_saved_here = position.has_current(state)

	local ok, err
	if state.open then
		ok, err = pcall(draw.draw, state, menu.feedback_active(state))
	else
		ok, err = pcall(draw.draw_fly_hint, state)
	end
	if not ok then
		frame_fails += 1
		if frame_fails <= 3 then log("menu drawing failed (" .. string.sub(tostring(err), 1, 100) .. ")") end
	end
end)
if not ok_frame then log("omni.on_frame could not be registered (" .. string.sub(tostring(err_frame), 1, 100) .. "); doing nothing") return end

-- Per-save position: a new game starts without one; loading a save slot restores that slot's point. Without the events
-- extension the point still works for the running session.
if omni.has("omni.events") and type(omni.on) == "function" then
	local ok_new, err_new = pcall(omni.on, "new_game", function()
		state.positions = {}
		state.has_saved_here = false
		position.cancel(state)
	end)
	if not ok_new then log("new_game event unavailable (" .. string.sub(tostring(err_new), 1, 80) .. ")") end

	local ok_load, err_load = pcall(omni.on, "save_loaded", function()
		state.positions = position.from_store()
		state.has_saved_here = position.has_current(state)
		position.cancel(state)
	end)
	if not ok_load then log("save_loaded event unavailable (" .. string.sub(tostring(err_load), 1, 80) .. ")") end

	local ok_unload, err_unload = pcall(omni.on, "level_unloading", function()
		menu.cancel(state)
		position.cancel(state)
		fly.cancel(state)
	end)
	if not ok_unload then log("level_unloading event unavailable (" .. string.sub(tostring(err_unload), 1, 80) .. ")") end
end

log("ready: R1 + Select opens the menu" .. (state.available.no_damage and "" or " (No Damage unavailable)") .. (state.available.unlimited_ammo and "" or " (Unlimited Ammo unavailable)") .. (state.available.speed and "" or " (Running Speed unavailable)"))
