# Known Limitations

This list is the honest boundary of the delivered project.

## 1. Verification limits

- **No 3D frame was ever displayed.** The VM has no display and only a headless
  Godot build. The look of the route, the train, the camera framing and the
  materials are **not verified**. Logic was verified headless; images were not.
- **No audio was heard.** Engine and horn samples are generated as valid
  `AudioStreamSample` data, but there was no audio output device to test them.
- **The Windows executable was not run.** It was built and its size checked;
  no Windows or Wine is available here.
- **The APK was not installed on a device.** It was built, aligned, signed with
  a debug key, verified with `apksigner`, and its manifest checked with `aapt`.
  Runtime behaviour on Android is unverified.

## 2. Missing from the original brief

- The eight analysis reports (`APK_ANALYSIS.md`, `GAME_ARCHITECTURE.md`,
  `TRAIN_PHYSICS.md`, `RENDERING_PIPELINE.md`, `ASSET_INVENTORY.md`,
  `PERFORMANCE_REPORT.md`, `REVERSE_ENGINEERING_LIMITATIONS.md`,
  `REIMPLEMENTATION_BLUEPRINT.md`) do not exist on the filesystem. They could
  not be read or preserved because they were never there.
- `/artifacts/` and `/workspace/app/` do not exist.
- The project is at `/workspace/chats/<chat>/trainz_reimplementation/` because
  `/workspace/trainz_reimplementation/` is not writable.

## 3. Importer limitations

- `.fbx`, `.gltf`, `.glb` are detected but not converted.
- `.kin` animations are detected but not imported; imported trains are static.
- Skinning data is not applied; no animated bogies or wheels from addons.
- `.texture` (compiled) and `.ja`/`.tja` archives are not decoded.
- Trainz material features beyond base colour texture (normal maps, specular,
  shaders) are not translated.
- `.gs` scripts are never executed.
- Attachment points are parsed and counted, but the game does not yet attach
  imported sub-meshes (bogies, pantographs) to them.
- Only geometry, UVs, normals, material names and textures were verified. Other
  chunk fields are skipped safely, but their meaning is not reconstructed.

## 4. Gameplay limitations

- One demo route with four variants and a passing loop; no route editor, no
  free placement of track.
- One player train (diesel locomotive and three coaches) and one AI train.
- Junctions exist in the network model and route selection, but there is no
  in-cab junction switch control while driving.
- Signals are block-occupancy signals with three aspects; there is no full
  interlocking, no route locking and no timetable.
- A simple collision guard applies an emergency brake; there is no derailment
  model, no buffer-stop collision, no wagon coupling/uncoupling in play.
- Steam locomotive architecture exists in code (regulator, boiler, water,
  cutoff) but the playable demo uses the diesel locomotive; no steam-only
  scenario is provided.
- Passengers, freight loading, scoring, missions and saving a game session are
  not implemented.
- Camera: driver, external, orbit and free modes exist. There is no cab
  interior model and no head-look with the mouse in driver mode.

## 5. Performance work not done

- No automatic LOD, no object pooling, no texture compression in the importer.
- No profiling on real hardware. See `PERFORMANCE_REPORT.md`.

## 6. Builds

- Windows: `build/windows/TrainzReimplementation.exe` (release template,
  embedded PCK).
- Android: `build/android/TrainzReimplementation.apk` — **debug-signed** with a
  local debug keystore. It is installable for testing, not for publishing. A
  release build needs a private keystore and a release export.
- The APK targets API 32 and minimum API 19 (Godot 3.5 defaults).
