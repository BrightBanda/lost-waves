# First-person movement and camera

## Controls

| Action | Key |
|---|---|
| Move | `W`, `A`, `S`, `D` |
| Sprint | hold `Shift` while moving forward |
| Jump | `Space` |
| Crouch | hold `Ctrl` |
| Toggle crafting panel | `C` (see `docs/CRAFTING.md`) |
| Pause / release the mouse | `Esc` (the `pause` action, handled by `GameManager`) |
| Capture the mouse | click inside the game window (while not paused) |

Crouching shrinks the collision capsule. The ceiling ray prevents standing up
under a low ceiling; the playground's crouch tunnel exercises this.

## Structure

| Path | What lives there |
|---|---|
| `src/player/player.gd` | Body state: jump timers, coyote time, jump buffering, crouch, sprint, camera wiring, optional planetary gravity and surface alignment |
| `src/player/player.tscn` | `CharacterBody3D`, capsule, ceiling ray, head/camera, state machine |
| `src/player/states/` | `Idle`, `Move`, `Jump`, `Fall` states |
| `src/player/player_state.gd` | Typed base state with the player reference |
| `src/core/state_machine/` | Shared node-based `StateMachine` and `State` |
| `src/core/components/first_person_camera.gd` | Mouse look, pitch clamp, crouch eye height, sprint FOV, head bob |
| `src/core/resources/scripts/movement_data.gd` | Movement tunables as a resource |
| `src/core/resources/movement/default_movement.tres` | Default movement profile used by the player |
| `src/levels/playground.tscn` | Test level with floor, walls, crates, platform and crouch tunnel |
| `tools/smoke_test.*` | Loads the level and checks the controller is wired up |
| `tools/movement_test.*` | Headless walk/sprint/jump/crouch/headroom/mouse-look assertions |

## Tuning

Movement values live on the `MovementData` resource
(`src/core/resources/movement/default_movement.tres`): walk, sprint and crouch
speeds, acceleration, air control, gravity, jump height and timing, coyote
time, jump buffer and stance heights.

Planetary mode adds two values used only when the player has a planet:
`planet_orientation_speed` (how quickly the body re-aligns to the surface) and
`planet_ground_stick_speed` (downward speed that keeps the body on the curved
ground). Without a planet the controller keeps the original global-Y behaviour.

See `docs/PLANET.md` for the spherical world and its tests.

Camera values are exports on the `Head` node in `player.tscn`:

- `mouse_sensitivity` degrees per pixel, `invert_look_y`, pitch clamp limits
- `default_fov`, `sprint_fov`, `fov_blend_speed`
- `stand_eye_height`, `crouch_eye_height`, `eye_height_speed`
- head-bob enable, amplitude, frequency, reference speed and blend speed
- `capture_mouse_on_ready`

Pausing and releasing the mouse are owned by `GameManager`
(`src/core/game_manager.gd`), not the camera; see `docs/CORE.md`. The camera
only re-captures the mouse when the player clicks into the view.

`FirstPersonCamera.look(relative_pixels)` is public, so touch or controller
look code can reuse the same yaw/pitch path.

## Tests

```bash
godot --headless --path . --quit-after 60 2>&1 | grep -E "ERROR|SCRIPT ERROR|Parse Error"
godot --headless --path . res://tools/smoke_test.tscn
godot --headless --path . res://tools/movement_test.tscn
```

Both tests print a `PASSED` line and exit non-zero on failure.
