--!nonstrict
-- The two gameplay hooks. Both checks read the shared state at call time, so toggling a row takes effect at once.
--
-- rac1.player.take_damage: void(i32 amount). Skipping the original means no hit points are taken. This does not cover code that
-- writes the health word directly or a death/respawn that never goes through this function.
-- rac1.weapon.take_ammo: i32(i32 item, i32 amount), 1 when the ammo was taken. Returning 1 without calling the original makes
-- the game believe a round was paid for while the ammo count stays unchanged.

local M = {}

function M.install(state, log)
	local available = { no_damage = false, unlimited_ammo = false }

	local function install(id, key, fn)
		if type(omni.has) == "function" and not omni.has(id) then
			log("optional hook " .. id .. " is not available; the " .. key .. " row is disabled")
			return
		end
		if type(omni.hook) ~= "function" then
			log("omni.hook is not available; the " .. key .. " row is disabled")
			return
		end
		local ok, err = pcall(omni.hook, id, fn)
		if ok then
			available[key] = true
		else
			log("hook " .. id .. " failed (" .. string.sub(tostring(err), 1, 100) .. "); the " .. key .. " row is disabled")
		end
	end

	install("rac1.player.take_damage", "no_damage", function(original, amount)
		if state.no_damage then return end
		return original(amount)
	end)

	install("rac1.weapon.take_ammo", "unlimited_ammo", function(original, item, amount)
		if state.unlimited_ammo then return 1 end
		return original(item, amount)
	end)

	return available
end

return M
