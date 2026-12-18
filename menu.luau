--!nonstrict
-- Cheat Menu: state, controller handling, and the on-screen menu behaviour.
-- The 18-byte pad report is the one OmniLoader hands to omni.on_pad: bytes 0 and 1 hold the PS2 buttons (active low), bytes
-- 2..5 the two sticks (0x80 is centred).

local M = {}

local band, bor, bnot, lshift, rshift = bit32.band, bit32.bor, bit32.bnot, bit32.lshift, bit32.rshift

M.PAD = {
	L2 = 0x0001, R2 = 0x0002, L1 = 0x0004, R1 = 0x0008,
	TRIANGLE = 0x0010, CIRCLE = 0x0020, CROSS = 0x0040, SQUARE = 0x0080,
	SELECT = 0x0100, L3 = 0x0200, R3 = 0x0400, START = 0x0800,
	UP = 0x1000, RIGHT = 0x2000, DOWN = 0x4000, LEFT = 0x8000,
}

local P = M.PAD
local OPEN_COMBO = bor(P.R1, P.SELECT)
local TOGGLE_KEYS = bor(P.CROSS, P.LEFT, P.RIGHT)

M.ROW_SAVE = 1
M.ROW_LOAD = 2
M.ROW_FLY = 3
M.ROW_SPEED = 4
M.ROW_NO_DAMAGE = 5
M.ROW_AMMO = 6
M.ROWS = 6

M.SPEED_STEPS = { 1.0, 1.5, 2.0 }

local FEEDBACK_TICKS = 110

function M.new()
	return {
		open = false,
		row = M.ROW_SAVE,
		fly = false,
		running_speed = 1.0,
		speed_index = 1,
		no_damage = false,
		unlimited_ammo = false,
		available = { fly = true, speed = true, no_damage = true, unlimited_ammo = true },
		-- Saved positions by level id (0..18), each { x, y, z, level }. main.luau restores the table from omni.save on save_loaded.
		positions = {},
		-- Whether the current level has a saved point; main.luau refreshes it every tick for the Load Position row.
		has_saved_here = false,
		-- The running Load Position job while the mod settles the hero at the saved point (position.luau), or nil.
		load = nil,
		-- Raw port 0 input of the newest report, read by fly.luau while Fly Mode is on.
		input = { active = false, lx = 0x80, ly = 0x80, rx = 0x80, ry = 0x80, buttons = 0 },
		-- Fields since the mod started, used only to time the feedback line.
		tick = 0,
		feedback = nil,
		feedback_until = 0,
		-- Raw button word of the previous report, and buttons kept away from the game until released.
		prev = 0,
		latch = 0,
	}
end

local function read_buttons(report)
	local b0 = buffer.readu8(report, 0)
	local b1 = buffer.readu8(report, 1)
	return bor(lshift(band(bnot(b0), 0xFF), 8), band(bnot(b1), 0xFF))
end

local function write_buttons(report, pressed)
	buffer.writeu8(report, 0, band(bnot(rshift(pressed, 8)), 0xFF))
	buffer.writeu8(report, 1, band(bnot(pressed), 0xFF))
end

local function read_sticks(st, report)
	local n = buffer.len(report)
	if n >= 6 then
		st.input.rx = buffer.readu8(report, 2)
		st.input.ry = buffer.readu8(report, 3)
		st.input.lx = buffer.readu8(report, 4)
		st.input.ly = buffer.readu8(report, 5)
	else
		st.input.rx, st.input.ry, st.input.lx, st.input.ly = 0x80, 0x80, 0x80, 0x80
	end
end

-- No buttons, centred sticks and zero pressure: the game sees no gameplay input while the menu is open.
local function neutralize(report)
	local n = buffer.len(report)
	for i = 0, n - 1 do
		local v = 0
		if i <= 1 then
			v = 0xFF
		elseif i <= 5 then
			v = 0x80
		end
		buffer.writeu8(report, i, v)
	end
end

function M.say(st, text)
	if text == nil or text == "" then return end
	st.feedback = text
	st.feedback_until = st.tick + FEEDBACK_TICKS
end

-- Close from the pad: every button held at this moment stays away from the game until it is released.
local function close_and_latch(st, buttons)
	st.open = false
	st.latch = buttons
	st.feedback = nil
	st.input.active = false
end

-- Close without holding anything back (mode change, level unload, menu support lost).
function M.cancel(st)
	st.open = false
	st.latch = 0
	st.feedback = nil
	st.input.active = false
end

local function toggle(st, key, label)
	if not st.available[key] then
		M.say(st, "NOT AVAILABLE")
		return
	end
	st[key] = not st[key]
	M.say(st, label .. (st[key] and " ON" or " OFF"))
end

local function cycle_speed(st, dir)
	if not st.available.speed then
		M.say(st, "NOT AVAILABLE")
		return
	end
	local n = #M.SPEED_STEPS
	local i = (((st.speed_index or 1) - 1 + dir) % n) + 1
	st.speed_index = i
	st.running_speed = M.SPEED_STEPS[i]
	M.say(st, string.format("RUNNING SPEED x%.1f", st.running_speed))
end

local function use_row(st, edge, actions)
	if st.row == M.ROW_SAVE then
		if band(edge, P.CROSS) ~= 0 then
			local _, msg = actions.save()
			M.say(st, msg)
		end
	elseif st.row == M.ROW_LOAD then
		if band(edge, P.CROSS) ~= 0 then
			local _, msg = actions.load()
			M.say(st, msg)
		end
	elseif st.row == M.ROW_SPEED then
		-- Left goes to the previous multiplier, Right / Cross to the next one (wrapping around).
		if band(edge, P.RIGHT) ~= 0 or band(edge, P.CROSS) ~= 0 then
			cycle_speed(st, 1)
		elseif band(edge, P.LEFT) ~= 0 then
			cycle_speed(st, -1)
		end
	elseif band(edge, TOGGLE_KEYS) ~= 0 then
		if st.row == M.ROW_FLY then
			toggle(st, "fly", "FLY MODE")
		elseif st.row == M.ROW_NO_DAMAGE then
			toggle(st, "no_damage", "NO DAMAGE")
		elseif st.row == M.ROW_AMMO then
			toggle(st, "unlimited_ammo", "UNLIMITED AMMO")
		end
	end
end

-- One pad report, before the game reads it. `gameplay`: the game is in normal play (not title, pause, cutscene, ...).
-- `actions.save()` / `actions.load()` return (ok, message). Returns the report when it changed it, nil when untouched.
function M.on_pad(st, port, report, gameplay, actions)
	if type(report) ~= "buffer" or buffer.len(report) < 2 then return nil end

	-- Port 0 drives the menu and Fly Mode. While the menu is open, Fly Mode is on, or a saved position is settling, the game
	-- gets no movement input from any port.
	if port ~= 0 then
		if st.open or st.fly or st.load ~= nil then
			neutralize(report)
			return report
		end
		return nil
	end

	local buttons = read_buttons(report)
	local edge = band(buttons, bnot(st.prev))
	st.prev = buttons
	st.input.buttons = buttons
	st.input.active = false

	if not gameplay then
		if st.open then M.cancel(st) end
		st.latch = 0
		return nil
	end

	if st.open then
		-- Circle, or R1 + Select pressed again, closes the menu. Cheats stay as they are.
		if band(edge, P.CIRCLE) ~= 0 or (band(buttons, OPEN_COMBO) == OPEN_COMBO and band(edge, OPEN_COMBO) ~= 0) then
			close_and_latch(st, buttons)
			neutralize(report)
			return report
		end
		if band(edge, P.UP) ~= 0 then
			st.row = st.row == 1 and M.ROWS or st.row - 1
		elseif band(edge, P.DOWN) ~= 0 then
			st.row = st.row == M.ROWS and 1 or st.row + 1
		else
			use_row(st, edge, actions)
		end
		neutralize(report)
		return report
	end

	-- The buttons that closed the menu stay hidden until released, so Circle / Select / R1 do not also act in the game.
	if st.latch ~= 0 then
		st.latch = band(st.latch, buttons)
		if st.latch ~= 0 then
			write_buttons(report, band(buttons, bnot(st.latch)))
			return report
		end
		return nil
	end

	-- R1 + Select still opens the menu while Fly Mode is on or a Load Position settle is running.
	if band(buttons, OPEN_COMBO) == OPEN_COMBO and band(edge, OPEN_COMBO) ~= 0 then
		st.open = true
		st.feedback = nil
		neutralize(report)
		return report
	end

	-- A Load Position settle: no gameplay input until the hero is back on the ground.
	if st.load ~= nil then
		read_sticks(st, report)
		neutralize(report)
		return report
	end

	-- Fly Mode: the raw sticks and buttons were saved above for fly.luau; the game sees a neutral pad.
	if st.fly then
		read_sticks(st, report)
		st.input.active = true
		neutralize(report)
		return report
	end

	return nil
end

-- Called every tick. Advances the feedback timer and expires old feedback.
function M.on_frame(st)
	st.tick += 1
	if st.feedback ~= nil and st.tick >= st.feedback_until then
		st.feedback = nil
	end
end

function M.feedback_active(st)
	return st.feedback ~= nil and st.tick < st.feedback_until
end

return M
