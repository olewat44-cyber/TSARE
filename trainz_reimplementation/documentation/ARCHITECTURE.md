# Architecture

Godot 3.5, GDScript only, GLES2 renderer. Every system is a script with no
dependency on the editor: the project runs headless and exports with no
resource-import step beyond the icon.

```
trainz_reimplementation/
  project.godot                autoloads, GLES2, main scene
  scenes/                      main menu, route select, loading, gameplay, UI
  scripts/
    train_physics/             vehicle, coupler, brake_system, train_sim
    locomotive/                locomotive_controller
    railway/                   track_path, track_network, track_signal, station
    camera/                    camera_rig
    gameplay/                  gameplay, hud, pause_menu, settings_panel,
                               route_builder, train_visual, content_manager,
                               importer_window, folder_browser, mesh_preview,
                               main_menu, route_select, loading_screen
    systems/                   settings_manager, content_registry, game_session,
                               ai_driver
  addons/trainz_content_importer/core/
                               config_parser, texture_txt, tga_decoder, im_parser,
                               im_mesh, obj_parser, asset_files, asset_inspector,
                               dependency_checker, importer, tsa_service
  tests/                       run_tests.gd (89 checks), integration_run.gd
  documentation/
  build/                       windows/ and android/ outputs
```

## Autoloads

| Name | Script | Role |
|---|---|---|
| `SettingsManager` | `scripts/systems/settings_manager.gd` | persistent settings, input map (created at runtime) |
| `TsaService` | `addons/.../tsa_service.gd` | single entry point: inspect, import, history, mesh scene, dependency graph |
| `ContentRegistry` | `scripts/systems/content_registry.gd` | scans `user://content` and `res://content`, removes content |
| `GameSession` | `scripts/systems/game_session.gd` | selected route and player locomotive between scenes |

## Train physics (`scripts/train_physics`)

The train is a set of point masses on a route, not an animation.

- `TrainVehicle`: mass, length, traction force and power, adhesion, running
  resistance `a + b·v + c·v²`, curve resistance, brake force, wheel radius,
  bogie spacing, per-vehicle state (`s`, `v`, brake pipe, cylinder, wheel angle).
- `Coupler`: spring-damper between adjacent vehicles, force applied to both
  masses, so slack action and run-in are possible.
- `BrakeSystem`: Westinghouse-style pipe. Handle sets a target pipe pressure
  (500 kPa release, 420 kPa full service drop, 500 kPa emergency drop). The
  head vehicle follows the handle at 45 kPa/s (fill) or 90 kPa/s (vent); the
  drop propagates backwards at 260 m/s. Each vehicle fills its cylinder from
  its own pipe pressure. Emergency vents at 400 kPa/s and forces full cylinders.
- `TrainSimulation`: per-vehicle force balance, adhesion limit with wheel-slip
  value, grade force `-m·g·sin(atan(grade))`, static-friction stop, semi-implicit
  Euler with substeps of at most 50 ms, coupler force pass, and route placement
  of each vehicle (`s` clamped to the route).

The controller only produces control values; it never moves the train.

## Locomotive (`scripts/locomotive`)

- Diesel-electric: 8 throttle notches, engine on/off, rpm target from notch and
  speed, fuel burn (25–245 L/h), dynamic brake.
- Steam: regulator, cutoff, boiler pressure with safety valve, water level,
  fire intensity; low water cuts the regulator.
- Audio: a generated loopable diesel rumble sample and a two-tone horn sample
  built at runtime (`AudioStreamSample`), pitch follows rpm/regulator.

## Railway infrastructure (`scripts/railway`)

- `TrackPath`: polyline with cumulative length, arc-length sampling,
  `sample_at` (position, tangent, grade, curve severity in degrees),
  `transform_at`, `nearest_distance`.
- `TrackNetwork`: segments between nodes, junctions with two options, Dijkstra
  routing, four route variants, passing loop, stations, signals.
- `TrackSignal`: block start/end, next-signal chaining, aspect from occupancy
  (train intervals overlapping the block) — clear / caution / danger.
- Demo line: Alpha Central – Junction 1 – Junction 2 – Bravo Halt –
  Charlie Junction – Delta Terminus, with a passing loop between J1 and J2 and
  three home signals.

## AI driver (`scripts/systems/ai_driver.gd`)

States: cruise, approach, stop, hold. Uses a speed-error controller, signal
aspects, speed limits, a per-stop braking curve, station stopping, and the gap
to the train ahead for collision avoidance. The demo AI service runs ahead of
the player and stops at Bravo and Charlie.

## Presentation

- `RouteBuilder`: ballast, rails, sleepers, platforms, station signs, signal
  posts with emissive lamp material, simple terrain and scattered trees.
  Meshes are reused between instances.
- `TrainVisual`: uses the imported locomotive mesh when available (largest
  body mesh) and placeholders otherwise; bogies and wheels rotate from wheel
  angle; imported textures are cached by path.
- `CameraRig`: driver (cab position), external chase, orbit, free fly; smooth
  interpolation on mode change; mouse zoom in orbit/external.
- `HUD`: speed, throttle/brake bars, brake pipe and state, reverser, next
  signal, next stop, AI state, FPS; on-screen buttons for touch (Android).

## Importer pipeline

`inspect -> validate -> copy source -> convert meshes -> convert textures ->
write asset.json -> write report.json -> history entry`

Imported layout (never in `res://`):

```
user://content/<category>/<slug>/
    asset.json     metadata, mesh/texture/dependency lists, status
    config.txt     original asset configuration
    report.json    full inspection report
    meshes/        .im or .obj used at runtime
    textures/      PNG conversions (originals kept in source/)
    source/        untouched copy of the addon folder
```

Existing content is not replaced unless the user confirms in the dialog; the
importer returns `needs_confirmation` first.

## Extensibility

- A new mesh format needs one parser plus an entry in
  `asset_inspector.SUPPORTED_MESH_EXTS` and `tsa_service.build_mesh_scene`.
- A new asset category only needs a mapping in
  `asset_inspector.category_for_kind`; the Content Manager lists whatever
  category folders exist.
- A new vehicle type only needs a `TrainVehicle` configured with different
  mass, traction and brake values.
