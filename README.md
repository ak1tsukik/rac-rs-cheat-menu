# Cheat Menu

An in-game cheat menu for **Ratchet & Clank 1** on RAC-RS (https://github.com/AsobiCodes/rac-rs), built as an OmniLoader script mod.

<img width="509" height="381" alt="preview" src="https://github.com/user-attachments/assets/f5fd0117-10a7-40ff-9119-df97bfbaf2e7" />

## Controls

Open the menu during normal gameplay with **R1 + Select**.

| Button | Action |
|---|---|
| D-pad up / down | Select a row |
| Cross | Use the selected row / toggle a switch / cycle Running Speed |
| Left / Right | Toggle Fly Mode, No Damage, and Unlimited Ammo; change Running Speed |
| Circle | Close the menu |
| R1 + Select | Open or close the menu |

While the menu is open, the game receives a neutral pad: Ratchet does not move, jump, aim, or fire. Enabled cheats stay on after the menu closes. The game itself keeps running; this menu does not pause it.

## Rows

- **Save Position** – stores Ratchet's current position for the current level / planet. Each level (0–18) has its own point, so Veldin, Novalis, and every other planet keep separate saved positions. He must be standing, running, or walking on the ground, with floor close below him; jumping, falling, and scripted states are refused. The whole per-planet map is kept per save slot when `omni.save` is available. A single point saved by version 1.0 is moved into its level's slot automatically.
- **Load Position** – returns Ratchet to the point saved for the current level. The right side shows `SAVED` when this planet has a point and `EMPTY` otherwise. The point is written slightly above the saved floor, and for a short time afterwards the mod holds Ratchet over that spot while gravity settles him. This prevents the old problem where loading while swimming or falling left him pushed into a wall. Input stays blocked during that short settle; if the first attempt does not settle, it is retried once from higher up. This is still not a noclip mode: collisions, gravity, camera, and velocity belong to the game. Loading does not restore facing, camera, or momentum, and points on moving or changed geometry can still be unsafe.
- **Fly Mode** – script-driven free flight. While it is on, the game gets a neutral pad and Ratchet's position follows a flight target after every tick:
  - Left stick: move forward / back and strafe relative to the facing direction.
  - Right stick left / right: turn the flight heading.
  - Cross or R2: rise. Square or L2: fall.
  - R1 + Select still opens the menu; Ratchet holds his position in the air while the menu is open.
  - Opening the menu or loading a position does not stop the game world, so enemies can still hit a flying Ratchet. Leaving gameplay (cutscene, level change, etc.) switches Fly Mode off.
  - This is not true noclip: it crosses open air, water, lava, pits, and ledges, but solid walls can block or push the target. Turning Fly Mode off returns Ratchet to normal gravity; he may fall if he is in the air.
- **Running Speed** – `x1.0`, `x1.5`, or `x2.0` for movement on foot. Left goes to the previous multiplier, Right or Cross to the next one. The mod hooks `rac1.player.set_planar_velocity(angle)`: it reads the hero's current ground speed, temporarily multiplies it, calls the game's original velocity calculation, and then restores the base speed. The normal acceleration, collision, camera, and movement code are kept, and the next tick starts from the unscaled value again. It does not affect Fly Mode, swimming, vehicles, or turrets. Jumps carry the higher running speed. The animation may lag slightly behind at `x2.0`. This row needs OmniLoader's memory access and the optional `rac1.player.set_planar_velocity` hook; when either is unavailable the row shows `N/A`. A value that does not look like a run speed is left untouched. If the base speed cannot be restored after the original ran, Running Speed switches itself off.
- **No Damage** – skips `rac1.player.take_damage`, so hits that use that function take no nanotech. It does not stop code that changes health directly, instant deaths, drowning handled outside damage, or falling out of the world and respawning.
- **Unlimited Ammo** – `rac1.weapon.take_ammo` reports success without taking ammo, so owned weapons do not use ammunition. Gadgets with their own counter are only covered if they use this function.

Rows whose optional hook is unavailable show `N/A`.

## Settings and compatibility

The mod has no player settings. It does not replace any RAC-RS built-in feature and declares no conflicts. It takes only optional hook points; on a RAC-RS build where one is missing, that row is disabled while the rest of the menu still works.

It needs RAC-RS with OmniLoader script mod support. The per-save position storage needs OmniLoader's save extension; without it, saved positions last for the running session only.

## Tested

Tested on the PAL (European) disc of Ratchet & Clank 1 with RAC-RS 0.7.1 on Windows. The NTSC disc was not tested and is not listed as supported.

## Installation

1. Unzip `cheat-menu-<version>.zip` into a folder named `cheat-menu` inside your RAC-RS `mods` folder, so that `mods\cheat-menu\omni-mod.json` exists. (The archive has the mod files at its top level.)
2. Enable **Cheat Menu** in the RAC-RS Launcher (Mods page), or under the title screen's Options > Mods, or add `cheat-menu` to `mods\active.txt`.
3. Like every script mod it is off until switched on. The mod is self-contained: it needs no modified game files. Open it in gameplay with R1 + Select.

## Files

- `main.luau` – wires the pad and frame callbacks, events, and modules.
- `menu.luau` – menu state, button edges, neutral pad, and feedback timing.
- `position.luau` – per-planet Save Position / Load Position, the load settle, and per-save storage.
- `fly.luau` – Fly Mode target, movement, turning, and hold.
- `speed.luau` – Running Speed multipliers and the `set_planar_velocity` hook.
- `cheats.luau` – the damage and ammo hooks.
- `draw.luau` – the overlay and the Fly Mode hint.

## License

MIT, see `LICENSE`.

This is a fan-made mod by ak1tsukik. It is not affiliated with, endorsed by, or sponsored by Sony Interactive Entertainment or Insomniac Games. It contains no game files; it needs the player's own copy of the game.
