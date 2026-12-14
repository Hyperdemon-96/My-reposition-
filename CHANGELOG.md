# DEAD MILE – Safe polish set (items 1, 2, 3, 5, 6, 7)

## Modified files

- `scripts/player/player.gd`
  - Stronger gun punch: model recoil 0.45, camera kick ~2.4°, recovery ~18°/s
  - One impact FX + one enemy_hit sound per shot (pellets no longer spam)
  - `_shoot_pellet` gains optional `emit_impact`; returns hit data for preferred impact
- `scripts/enemies/enemy.gd`
  - `take_damage(..., play_hit_sound := true)` – caller can silence per-pellet hits
  - Spawn rise: `collision_mask = 0` until fully up; collision Y synced to model
  - Orange windup / runner-telegraph material tell (`_warn_material`)
- `scripts/world/world.gd`
  - Tracer pool (24) + impact particle pool (16) with recycle-oldest
  - Pooled nodes hidden/restarted instead of queue_free
  - Damage direction forwarded to HUD
- `scripts/ui/hud.gd`
  - Low-ammo amber colour at ≤25% of mag size
  - Directional damage wedge (ColorRect rotated about crosshair)
- `scripts/world/environment_builder.gd`
  - Medium shadow distance 84 (was 120)
- `scripts/world/prop_factory.gd`
  - Size quantisation (rock/cactus/dead-tree/debris) to limit MeshFactory cache
  - Shadows disabled on cactus / dead-tree (small props)

## Added files

- `CHANGELOG.md` (this file)

## Deleted files

- None

## Not changed (as requested)

- `scenes/player.tscn` collision_mask left untouched (still includes demon layer)
- Pickup audio left untouched (both `pickup.gd` and `player.apply_pickup` still play)

## Issues left untouched

- Separation steering still O(n²)
- No new enemy types / balance retunes
- Character meshes / weapon meshes unchanged
- GL Compatibility renderer unchanged
- MeshFactory key format unchanged (quantisation only at call sites)
