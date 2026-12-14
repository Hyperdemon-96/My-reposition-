# DEAD MILE - Testing report

Engine: official Godot 4.7.2-stable (linux x86_64), run in this audit environment.

## Defects found and fixed
1. `scripts/world/endless_terrain.gd` (2 places): `BaseMaterial3D.TEXTURE_REPEAT_ENABLED` does not exist; `texture_repeat` is a bool. Parse error -> EndlessTerrain failed to load -> `world.tscn` could not start. Fixed (`= true`).
2. `scripts/world/endless_terrain.gd` `_update_dust()`: `CPUParticles3D.amount_ratio` does not exist; runtime error every frame. Fixed by modulating particle colour alpha, preserving the intended dust-gust effect.
3. `project.godot`: feature tag updated from "4.2" to "4.7".

No other defects found. All 29 original files were present, scene/script/resource paths resolve, autoloads initialise, 18 global classes register.

## VERIFIED by execution (Godot 4.7.2)
- Project import and class registration: clean.
- Every .gd file under scripts/ and autoload/ loads; all 5 scenes load.
- Main menu -> New Game -> World; Settings/Statistics panels open and close; all 4 settings sliders operate.
- Player movement, sprint and dodge via injected key events: player advances down the road.
- Enemy spawning by SpawnDirector; all 5 types (walker, runner, crawler, brute, stalker) spawn and die through take_damage; kills, score and combo update.
- Firing (LMB): magazine 30 -> 20 and a brute enemy took damage from raycast hits.
- Pickups, explosions, tracers, impacts and floating text spawn without error.
- Pause/resume; lethal damage -> death state -> game-over panel -> records saved; natural death from enemy attacks; Restart Run starts a fresh run (score reset, time_scale 1.0); Main Menu returns to the menu.
- Quality Low and High settings run without errors.
- Real OpenGL rendering (Mesa llvmpipe under Xvfb): screenshots of menu, gameplay HUD (HQ on horizon, score, combo, integrity, ammo, weapon bar) and game-over screen looked correct.

## NOT verified
- Audio audibility (only a dummy audio driver; synthesis code ran without error).
- Real-hardware framerate (software rendering only).
- Mouse-look/gamepad feel (cannot be exercised headless); weapons 2-4 firing not individually fire-tested (switching input exercised without errors).
- Windows export (no export templates available).
- Game balance/difficulty tuning.

## Known harmless message
Under the headless dummy renderer only, one run printed `material_get_instance_shader_parameters: Parameter "material" is null`. It did not occur under the real GL renderer.
