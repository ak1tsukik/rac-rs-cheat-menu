--!nonstrict
-- Immediate-mode overlay in the game's 512 x 448 HUD space. Drawn on every tick while the menu is open; OmniLoader clears it
-- automatically when the menu closes.

local M = {}

local COL = {
	panel = 0x0B1220E8,
	accent = 0x60A5FACC,
	shadow = 0x000000B0,
	title = 0xFFD166FF,
	text = 0xF8FAFCFF,
	selected = 0x2563EBCC,
	off = 0xF87171FF,
	on = 0x4ADE80FF,
	disabled = 0x94A3B8C0,
	footer = 0xCBD5E1FF,
	hint = 0xFDE68AFF,
}

local PANEL_X, PANEL_Y, PANEL_W, PANEL_H = 76, 58, 360, 316
local ROW_Y, ROW_H = PANEL_Y + 58, 32

local function rect(d, x, y, w, h, colour)
	d.rect(x, y, w, h, colour, { layer = "menu" })
end

local function text(d, x, y, s, size, colour, align)
	d.text(x, y, s, {
		size = size,
		color = colour,
		shadow = COL.shadow,
		align = align or "left",
		layer = "menu",
	})
end

local function value_of(state, key)
	if not state.available[key] then return "N/A", COL.disabled end
	if state[key] then return "ON", COL.on end
	return "OFF", COL.off
end

local function draw_row(d, state, index, label, value, value_colour, enabled)
	local y = ROW_Y + (index - 1) * ROW_H
	local selected = state.row == index
	if selected then
		rect(d, PANEL_X + 12, y - 5, PANEL_W - 24, ROW_H - 2, COL.selected)
	end
	local c = (enabled == false) and COL.disabled or COL.text
	text(d, PANEL_X + 26, y, string.format("%d", index), 0.85, selected and COL.title or COL.footer)
	text(d, PANEL_X + 52, y, label, 1.0, c)
	if value ~= nil then
		text(d, PANEL_X + PANEL_W - 26, y, value, 1.0, value_colour or c, "right")
	end
end

function M.draw(state, feedback_visible)
	local d = omni.draw

	rect(d, PANEL_X, PANEL_Y, PANEL_W, PANEL_H, COL.panel)
	rect(d, PANEL_X, PANEL_Y, PANEL_W, 2, COL.accent)
	rect(d, PANEL_X, PANEL_Y + PANEL_H - 2, PANEL_W, 2, COL.accent)

	text(d, PANEL_X + 20, PANEL_Y + 16, "CHEAT MENU", 1.3, COL.title)
	text(d, PANEL_X + PANEL_W - 20, PANEL_Y + 21, "RATCHET & CLANK", 0.75, COL.footer, "right")
	rect(d, PANEL_X + 18, PANEL_Y + 43, PANEL_W - 36, 1, COL.accent)

	draw_row(d, state, 1, "SAVE POSITION", nil, nil, true)
	draw_row(d, state, 2, "LOAD POSITION", state.has_saved_here and "SAVED" or "EMPTY", state.has_saved_here and COL.on or COL.disabled, true)
	draw_row(d, state, 3, "FLY MODE", state.fly and "ON" or "OFF", state.fly and COL.on or COL.off, true)
	local speed_available = state.available.speed ~= false
	local speed_value = speed_available and string.format("x%.1f", state.running_speed or 1.0) or "N/A"
	draw_row(d, state, 4, "RUNNING SPEED", speed_value, speed_available and COL.hint or COL.disabled, speed_available)
	local nd_value, nd_colour = value_of(state, "no_damage")
	draw_row(d, state, 5, "NO DAMAGE", nd_value, nd_colour, state.available.no_damage)
	local ammo_value, ammo_colour = value_of(state, "unlimited_ammo")
	draw_row(d, state, 6, "UNLIMITED AMMO", ammo_value, ammo_colour, state.available.unlimited_ammo)

	if feedback_visible and state.feedback ~= nil then
		text(d, PANEL_X + PANEL_W / 2, PANEL_Y + 238, state.feedback, 0.9, COL.hint, "center")
	end

	text(d, PANEL_X + PANEL_W / 2, PANEL_Y + 262, "UP/DOWN: SELECT   CROSS: USE/TOGGLE", 0.78, COL.footer, "center")
	text(d, PANEL_X + PANEL_W / 2, PANEL_Y + 278, "CIRCLE / R1 + SELECT: CLOSE", 0.78, COL.footer, "center")
end

-- Small hint at the bottom of the HUD while Fly Mode is active and the menu is closed (does not pause or alter input).
function M.draw_fly_hint(state)
	if not (state.fly and state.flight ~= nil and state.flight.active) then return end
	local d = omni.draw
	rect(d, 36, 414, 440, 24, COL.panel)
	text(d, 256, 419, "FLY MODE - STICK: MOVE   RIGHT STICK: TURN   CROSS/R2: UP   SQUARE/L2: DOWN", 0.7, COL.hint, "center")
end

return M
