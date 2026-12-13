# Performance Report

## 1. Measurement status

No frame time, GPU time or memory figure was measured. The host has no display
server and no GPU; the only Godot binary used is headless (dummy rasterizer).
This report therefore lists the design decisions and the static numbers that
were measured (geometry, file sizes, memory of the running process), and marks
everything else as **unmeasured**.

| What | Result |
|---|---|
| Frame rate on desktop | Unmeasured |
| Frame rate on Android | Unmeasured |
| GPU draw calls | Unmeasured |
| Peak RAM on device | Unmeasured |
| Headless test process RSS | about 105 MB while loading the project and scenes |
| Windows build size | 38.3 MB (executable with embedded PCK) |
| Android debug APK size | 24.9 MB |

## 2. Design decisions for low-end hardware

- Renderer: GLES2 (`quality/driver/driver_name="GLES2"`), no Godot 4 features.
- Textures imported with ETC1 enabled for Android
  (`vram_compression/import_etc=true`), ETC2 disabled.
- Shadow atlas 1024 in project settings; `quality_level` 0 sets MSAA off and a
  1024 atlas, level 1 uses 2x MSAA / 2048, level 2 uses 4x MSAA / 4096.
- Directional shadow with two splits, maximum distance 260 m; shadows can be
  turned off in Settings.
- Fog hides the far end of the line (250–1200 m) instead of drawing distant
  detail.
- No custom post-processing, no SSAO, no screen-space reflections.
- Mesh reuse: route props (sleepers, trees, signal posts, platform parts) use
  shared `Mesh` resources; texture images are cached by path in a dictionary
  shared by every built mesh.
- Physics runs at a fixed 60 Hz step inside `_physics_process`, with at most
  five steps per frame, so a slow frame does not explode the simulation.
- The AI train is simulated at 4 Hz and rendered every frame.
- Imported content is read from `user://` on demand; nothing is preloaded into
  the menu, so an empty library starts fast.

## 3. Content cost (measured on the sample addons)

| Asset | Geometry |
|---|---|
| `rel1.im` (track) | 44 vertices, 22 triangles |
| CC206 body meshes | 17 `.im` files, sizes from a few KB to a few MB |
| TGA textures | 512x512, 24/32-bit (about 0.75–1 MB decoded each) |

The demo route itself is generated from a few hundred vertices per segment;
the largest single mesh in the running scene is a rail or a platform piece.

## 4. Known performance gaps

These were required by the brief and are **not implemented**:

- Automatic LOD generation for imported meshes.
- Object pooling for repeated props (meshes are shared, nodes are not pooled).
- Texture compression on import (PNG is written; GPU compression is left to
  Godot's import settings, which the in-game importer does not control).
- Occlusion culling or manual chunked visibility.
- A stress test with many imported trains at once.

Frustum culling is Godot's default per-`MeshInstance` culling and is active,
but it was not measured.

## 5. What to check on a real device

1. FPS with shadows on and off at the Low and High quality levels.
2. Memory after importing several locomotives with large TGA textures.
3. Load time of the gameplay scene with an empty library and with imported
   content.
4. Draw calls in the route (Godot's debugger Monitor tab gives the number).
