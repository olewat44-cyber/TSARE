# Compatibility Report (Trainz addons)

This report covers only what was implemented and tested. A format is listed as
supported only when the importer parses it and a real or synthetic file was
converted successfully.

## 1. Compatibility status values

| Status | Meaning |
|---|---|
| Fully compatible | All meshes parsed, all textures resolved, no missing dependencies |
| Partially compatible | Some mesh, texture or dependency problem; import still works |
| Requires conversion | Asset has no mesh of a supported type, or textures need conversion |
| Missing dependencies | No mesh could be parsed and non-built-in KUIDs are absent |
| Unsupported | Unknown `kind`, or every mesh is in a format this importer cannot read |

## 2. Format support

| Format | Status | Notes |
|---|---|---|
| `.im` (Auran Indexed Mesh) | **Parsed** | `JIRF` → `IDXM`, chunks `INFO`, `CHNK`, `MATL`, `GEOM`, `ATCH`, `SKEL`, `INFL`. Positions, normals, UVs, indices, material names, texture references and attachments are read. Z-up is rotated to Y-up. Unknown chunks are skipped and reported. |
| `.obj` | **Parsed** | Groups, vertices, normals, UVs, indices, `mtllib` texture lookup. |
| `.texture.txt` | **Parsed** | Primary and alpha texture indirection, resolves to the real image file. |
| `.tga` | **Decoded in GDScript** | Types 2, 10, 3, 11; 8/24/32-bit and RLE. Verified against a Python decode of a real addon texture. |
| `.png`, `.jpg`, `.bmp`, `.webp` | **Decoded** | Converted to PNG on import so exported builds can load them without editor import. |
| `.wav`, `.ogg`, `.mp3` | **Copied** | Not converted; Godot loads them at runtime. Audio is not wired per asset yet. |
| `.fbx`, `.gltf`, `.glb` | **Not converted** | Detected and reported. Conversion would need the Godot editor importer; there is no in-game parser. |
| `.kin` (animation) | **Not converted** | Detected only. Animation semantics were not verified, so no claim is made. |
| `.trainzmesh` | **Not converted** | Detected only. |
| `.texture` (compiled) | **Unsupported** | Detected and listed as an issue. No decoder written. |
| `.ja` / `.tja` archives | **Unsupported** | Detected and listed as an issue. Archive structure was not verified. |
| `.gs` scripts | **Not executed** | Recognised as Trainz scripts and listed. They depend on the Trainz API, and running untrusted scripts is not acceptable. |
| `.exe`, `.dll` | **Rejected** | Listed as unsupported; never executed. |

## 3. Test evidence

### 3.1 Track addon (`OBJEK REL`)

| Check | Result |
|---|---|
| `config.txt` parse | OK, `kind "track"` |
| `rel1.im` parse | OK, 44 vertices, 22 triangles |
| Texture resolution | `rtm_0001.texture.txt` → `RTM_0001.jpg` |
| Import | OK, `asset.json`, copied mesh, converted PNG, `source/` copy |
| Overwrite protection | Second import returned `needs_confirmation` |

### 3.2 Locomotive addon (`CC206`)

| Check | Result |
|---|---|
| Meshes | 17 `.im` files parsed |
| Images | 53 images referenced; textures resolved through `.texture.txt` to JPG/TGA |
| Dependencies | 15 entries found, 14 not installed locally |
| Category | `locomotives` (`kind "traincar"`, `engine 1`) |
| Status | `partially_compatible` (missing dependencies and missing textures) |
| `attach_mesh.im` | 69 attachments parsed |

The 14 missing dependencies are mostly built-in Trainz KUIDs (`-3:...`,
`-2:...`) and the enginespec. Built-in KUIDs are reported separately and are
never counted as "installed". This is the correct result for a single addon
imported without the rest of the Trainz library.

### 3.3 Synthetic fixtures

- 8x8 TGA with known pixels: decoded correctly.
- All 89 automated checks pass (`tests/run_tests.gd`), including TGA
  round-trip, texture.txt resolution, config parsing, KUID-table extraction,
  cycle detection, coupler force symmetry, brake pipe drop and gradient sign.

## 4. Physical and visual fidelity of imported assets

Parsed and imported correctly:

- Geometry, normals, UVs and material grouping.
- Texture images and material base colour textures.
- Attachment names and transforms.

**Not** reconstructed:

- Trainz material flags beyond name and base texture (no normal maps,
  specular, or Trainz shader translation).
- Skinning (bone weights are read as chunk data but not applied; static pose
  only).
- Animations, LOD meshes, coronas, particle effects, cab interiors.
- Trainz-specific shader behaviour (weathering, environment reflection).

An imported locomotive therefore appears with its body geometry and textures
but without animated parts. The game states this in the importer report and in
`KNOWN_LIMITATIONS.md`.

## 5. Content safety rules applied

- Original addon folders are copied, never edited.
- Imported content goes to `user://content`, never to `res://`.
- Existing imported content is replaced only after explicit confirmation.
- No DRM, encryption, account or content-protection mechanism is bypassed.
  Content that fails to parse is reported, not forced.
