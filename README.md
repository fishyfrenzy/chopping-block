# CHOPPING BLOCK — Step 1 (Godot 4 PSX Tabletop RPS)

A PSX-style 3D roguelike Rock-Paper-Scissors tabletop game built in **Godot 4** (`config_version=5`, opens cleanly in **Godot 4.3 / 4.4 / 4.5+**) inspired by *Buckshot Roulette*, *CloverPit*, and *Balatro*.

---

## Quick Start

1. Pull this repository and open **`project.godot`** in **Godot 4.3+**.
2. Wait 2 seconds for Godot to import the 5 `.glb` models in `assets/models/`.
3. Press **Play (`F5`)**!

### Controls
| Input | Action |
|---|---|
| `SPACE` / `ENTER` or Click | Ante fingers / Advance Round / Play Again |
| `1` / `Q` or Click **ROCK** | Throw Rock |
| `2` / `W` or Click **PAPER** | Throw Paper |
| `3` / `E` or Click **SCISSORS** | Throw Scissors |
| `R` or Click **REATTACH** | Between Rounds: Pull a finger from the Finger Jar and snap it back onto your hand |

---

## Step 1 Scope Included

- **Minimalist Buckshot-style Tabletop**: Dark wooden desk under a gently swaying caged overhead spotlight, your articulated low-poly hand vs. the Dealer's hand across the table.
- **Crunchy RPS Game Feel**: 3-beat rhythmic table pump, articulated Rock / Paper / Scissors hand poses, hit-stop freeze frames, impact flash, trauma screen shake, and lamp recoil.
- **Fingers = Ante, Currency & Quota**:
  - Escalating rounds (**Best-of-3** for Rounds 1–2, **Best-of-5** for Rounds 3+) with escalating **Finger Ante** (`1, 2, 3...`) and **Finger Quota**.
  - Anted fingers physically detach from your hand (exposing severed stumps) and drop onto the desk.
  - **The Finger Jar**: Every clash you win drops a physical `RigidBody3D` severed finger straight into the glass mason jar beside you.
  - **Between Rounds**: Take fingers out of the Finger Jar and physically reattach them onto your hand before starting the next round.
- **Authentic PSX Pipeline**: Low-res `SubViewport` (`stretch_shrink = 3`, nearest-neighbor), clip-space vertex snapping (`shaders/psx_surface.gdshader` & `psx_glass.gdshader`), and 15-bit color crush + 4x4 ordered Bayer dithering + vignette (`shaders/psx_postprocess.gdshader`).
- **Strictly Out of Scope for Step 1**: No audio/SFX, no shop/rings/upgrades/meta-progression, and no bundled AI textures.

---

## 3D Models & ChatGPT UV Texture Workflow

All 5 ultra-low-poly models are provided as **`.glb` + `.obj`** in `assets/models/`, paired with clean, non-overlapping, labeled **1024×1024 UV templates** in `assets/uv_templates/`:

| Model | Geometry | UV Template | Drop-In Texture Filename |
|---|---|---|---|
| `desk` | Tabletop + aprons + 4 tapered legs (76 tris) | `assets/uv_templates/desk_uv_template.png` | `assets/textures/desk_albedo.png` |
| `hand_modular` | Palm + wrist + 5 articulated 2-segment fingers + 5 stumps (482 tris) | `assets/uv_templates/hand_modular_uv_template.png` | `assets/textures/hand_modular_albedo.png` *(optional: `hand_enemy_albedo.png`)* |
| `severed_finger` | Standalone digit with fingernail + severed stump base (98 tris) | `assets/uv_templates/severed_finger_uv_template.png` | `assets/textures/severed_finger_albedo.png` |
| `finger_jar` | Hollow 12-sided glass mason jar + separate metal screw lid (336 tris) | `assets/uv_templates/finger_jar_uv_template.png` | `assets/textures/finger_jar_albedo.png` |
| `overhead_lamp` | Cord + socket + industrial shade + wire cage + bulb (396 tris) | `assets/uv_templates/overhead_lamp_uv_template.png` | `assets/textures/overhead_lamp_albedo.png` |

See [`assets/textures/README.md`](assets/textures/README.md) for the exact ChatGPT prompt & drop-in instructions — textures placed in `assets/textures/` auto-load into the PSX shaders with nearest-neighbor filtering!

### Tweaking Models in Blender
- Open **`tools/blender/generate_models.py`** in Blender 4.x (**Scripting** tab → **Run Script**) to inspect or modify all 5 models in clean Collections, or re-export via:
  ```bash
  blender --background --python tools/blender/generate_models.py -- --export
  ```
- You can also regenerate the deterministic `.glb` + `.obj` + labeled UV PNG templates outside Blender at any time with:
  ```bash
  python3 tools/generate_assets.py
  ```
