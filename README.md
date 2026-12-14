# Headless test scripts

Run from the project root with Godot 4.7.2, e.g.:

    godot --headless --path . --script tests/smoke.gd
    godot --headless --path . --script tests/gameplay.gd
    godot --headless --path . --script tests/ui.gd
    godot --headless --path . --script tests/quality.gd
    godot --headless --path . --script tests/fire.gd
    godot --headless --path . --script tests/fx.gd

`shots.gd` needs a real renderer (e.g. `xvfb-run godot --path . --rendering-driver opengl3 --script tests/shots.gd`)
and writes PNGs to /tmp. Tests write to the normal `user://` save file, so delete
`dead_mile_save.cfg` afterwards if you want clean records.
