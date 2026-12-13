# Trainz Reimplementation

An independent railway simulator in Godot 3.5 (GLES2) with a Trainz addon
importer. It uses its own physics, railway model, rendering and content
pipeline; it is not a copy of the Trainz engine.

## Run

Requires Godot **3.5** (the project uses 3.5 APIs only).

```sh
godot --path .                    # run the game
godot --path . --editor           # open in the editor
```

Builds in this folder:

- `build/windows/TrainzReimplementation.exe` — Windows release build (PCK embedded)
- `build/android/TrainzReimplementation.apk` — Android **debug** build (debug key)

Exported builds keep imported content in the user data folder, so the importer
works the same in the exported game.

## Controls

| Action | Key |
|---|---|
| Throttle up / down | `W` / `S` or `↑` / `↓` |
| Train brake apply / release | `B` / `N` or `←` / `→` |
| Reverser forward / reverse | `R` / `F` |
| Emergency brake | `X` |
| Horn | `H` (hold) |
| Next camera | `C` |
| Free camera | `V` |
| Toggle AI driver | `T` |
| Pause menu | `Esc` or `P` |
| Hide HUD | `F1` |

Android: on-screen buttons for throttle, brake, reverser, horn, emergency,
camera and pause. Screen ratio is 16:9 and the UI scales with the window.

## Trainz content

Open **Import Trainz Addon** on the main menu:

1. Put extracted addons under `user://addons` (or type any folder).
2. **Scan folder** finds folders that contain `config.txt`.
3. Select one: the report shows name, KUID, kind, meshes, textures,
   dependencies and a compatibility status.
4. **Preview model**, **View dependencies**, **View conversion errors**.
5. **Import selected** copies and converts the asset to
   `user://content/<category>/<slug>/`. Existing content asks before overwrite.
6. **Import history** lists past imports.

Supported for conversion: `.im` (static geometry), `.obj`, `.texture.txt`,
`.tga`, `.png`, `.jpg`, `.bmp`, `.webp`, `.wav`/`.ogg` (copied).
Not converted: `.fbx`, `.gltf`, `.glb`, `.kin`, `.trainmesh`, `.texture`,
`.ja`. See `documentation/COMPATIBILITY_REPORT.md`.

The Content Manager lists every imported asset by category, previews meshes,
shows metadata and dependencies, and removes content from `user://` only.

## Tests

```sh
godot --path . --no-window -s res://tests/run_tests.gd
godot --path . --no-window -s res://tests/integration_run.gd
```

`run_tests.gd` runs 89 checks over the parser, importer, physics, brakes,
couplers, route, signals and AI. `integration_run.gd` loads every scene
headless and reports script errors.

## Documentation

- `documentation/INSPECTION_REPORT.md` — what was in the workspace and what was not
- `documentation/ARCHITECTURE.md`
- `documentation/COMPATIBILITY_REPORT.md`
- `documentation/PERFORMANCE_REPORT.md`
- `documentation/KNOWN_LIMITATIONS.md`

## Rebuild the Android APK

The export needs a JDK and Android build-tools. In this environment they lived
in `/tmp` and Editor Settings pointed at them:

```
export/android/android_sdk_path = "/tmp/android-sdk"
export/android/debug_keystore   = "/tmp/debug.keystore"
```

Then:

```sh
godot --path . --export-debug "Android" build/android/TrainzReimplementation.apk
```

Windows: `godot --path . --export "Windows Desktop" build/windows/TrainzReimplementation.exe`
