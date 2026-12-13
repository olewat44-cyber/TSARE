# Inspection Report

Date: 2026-12-13
Engine: Godot 3.5.stable (official build 991bb6ac7), headless Linux binary
Host: Ubuntu 24.04, no display server, no root

## 1. What was found in the workspace

| Expected location | Result |
|---|---|
| `/artifacts/` | Does not exist |
| `/workspace/app/` | Does not exist |
| `/workspace/` | Read-only for the current user; the project could not be created there |
| Eight analysis reports (APK_ANALYSIS.md ... REIMPLEMENTATION_BLUEPRINT.md) | **None of them exist anywhere on the filesystem** |

The eight reports named in the brief could not be read because they are not
present. No substitute documents were invented, and no report was overwritten.
This project was built from primary evidence instead: the Android Trainz
Simulator package and two real Trainz addon archives that were present in the
chat folder.

Because `/workspace/trainz_reimplementation/` is not writable, the project lives
at:

```
/workspace/chats/8c767d02da57eafb30c3c096/trainz_reimplementation/
```

This is the only path deviation from the brief. Everything else
(project layout, importer, game, docs, builds) is inside that folder.

## 2. Primary evidence used

### 2.1 Android package (`base.apk`)

- Contains native libraries (`lib/armeabi-v7a/*.so`, `lib/arm64-v8a/*.so`).
- Contains `assets/TrainzResources/`, including `.gs` script files
  (`locomotive.gs`, `train.gs`, `track.gs`, `signal.gs`, `junction.gs`, and
  others), engine sound assets and UI resources.
- The package was only read. It was not modified, repacked or redistributed.

Useful for this project: the asset layout (`TrainzResources`), the naming of
runtime concepts (loco / train / track / signal / junction), and confirmation
that the shipped game is a data-driven asset system. The native libraries were
**not** disassembled or decompiled in this pass, so no engine internals were
recovered from them.

### 2.2 Addon sample A: `CC206.zip`

A real locomotive addon (`kai___cc2061323_v_1_2.im` and 16 more `.im` files,
textures, `config.txt`).

Verified from its `config.txt`:

```
kind        "traincar"
engine      1
mass        90000
kuid        <kuid:-2:1085>
enginespec  <kuid:30204:51000>
```

Importer result on this folder: 17 meshes parsed, 53 images referenced,
15 dependencies found, 14 missing from the local library, status
`partially_compatible`.

### 2.3 Addon sample B: `OBJEK REL.zip`

A track asset with `rel1.im`, `config.txt`, `rtm_0001.texture.txt` and
`RTM_0001.jpg`.

- `config.txt`: `kind "track"`, `mesh-length 2.37` and `30`.
- `rel1.im`: 44 vertices, 22 triangles, parsed and converted to an `ArrayMesh`.
- Texture resolved through the `.texture.txt` indirection to the JPG file.

### 2.4 Binary format evidence

The `.im` layout was established from the real files (Auran `IDXM` container:
`JIRF` header, then `INFO`, `CHNK`, `MATL`, `GEOM`, `ATCH`, `SKEL`, `INFL`
chunks) and cross-checked against a public description of the same container.
It was not guessed: every chunk read is bounds-checked and unknown chunks are
skipped, not assumed.

The TGA decoder was validated two ways:

1. A synthetic 8x8 fixture with known pixel values.
2. A real 512x512 addon texture decoded in GDScript and independently decoded
   with a Python reference; the pixel at (511, 511) matched exactly
   (117, 102, 58, 202).

## 3. Tools available

| Tool | Status |
|---|---|
| Godot 3.5 headless | Installed and used for every test and build |
| Godot 3.5 export templates | Installed (`windows_64`, `android_debug`, `android_release`, ...) |
| JDK 17 (Temurin) | Downloaded to `/tmp/jdk` for `keytool` / `apksigner` |
| Android build-tools 34.0.0 | Downloaded to `/tmp/android-sdk` |
| Android platform-tools | Downloaded to `/tmp/android-sdk` |
| Image decoding | In-project (TGA in GDScript, PNG/JPG via `Image`) |
| Compilers | None needed; GDScript only |

The JDK/SDK live in `/tmp` and are not part of the deliverable. A rebuild of
the APK needs them again (see README).

## 4. What remains unknown

- The Trainz native engine internals (the `.so` libraries were not reversed).
- The exact runtime meaning of every `.im` chunk flag; supported geometry is
  read, unknown data is preserved in the source copy and reported.
- `.kin` animation semantics, `.ja` archives and compiled `.texture` files were
  identified but **not** converted.
- Whether any given commercial addon renders identically; only the two sample
  addons plus synthetic fixtures were tested.
- Real-device performance (no Android device, no GPU, no display in this VM).

## 5. Honest limitation of this inspection

No 3D frame was rendered or viewed during development. The host has no X
display and the available Godot build is headless (dummy rasterizer), so the
game's look, camera framing and material appearance are **unverified**.
Logic, parsing, physics and export were verified by headless runs, unit tests
and package inspection only.
