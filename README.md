# CHOPPING BLOCK — Godot 4 PSX/PS2 Tabletop RPS

A dark PSX/PS2-style 3D roguelike Rock-Paper-Scissors tabletop game built in **Godot 4** (`config_version=5`, opens cleanly in **Godot 4.3 / 4.4 / 4.5+**) inspired by *Buckshot Roulette*, *CloverPit*, and *Balatro*.

---

## Play Standalone (Zero Install)

Download the latest release from **GitHub Releases** (`Windows`, `macOS Universal`, or `Linux`), unzip, and double-click to play — no Godot installation required.

Or open **`project.godot`** directly in **Godot 4.3+** and press **F5**.

---

## Controls

| Input | Action |
|---|---|
| `SPACE` / `ENTER` or Click | Ante fingers / Confirm Chop / Advance Round / Play Again |
| `1` / `Q`, `2` / `W`, `3` / `E` or Click | **Rock**, **Paper**, **Scissors** (Right Hand) |
| `A` / `D` or `←` / `→` (or Click) | Aim Cleaver across Enemy's fingers during Chop Selection |
| `R` or Click **REATTACH** | Between Rounds: Pull a finger from the Finger Jar and reattach it onto your **Left Hand** |

---

## Core Gameplay & Visuals

- **Dual-Hand Chopping Loop**:
  - **Your Left Hand** = Stake / Chopping hand (future Rings hand). When you Ante, your Left Hand lays splayed on the **Chopping Block** while the Dealer scans and chops off a finger with the **Cleaver**.
  - **Your Right Hand** = RPS throwing hand & pinning hand. When you win an RPS clash, your Right Hand pins the Enemy's Left Hand onto the Chopping Block — **you aim the Cleaver** (`A`/`D`) to pick which specific Enemy finger to sever, then slam it down (`SPACE`) and watch it drop physically (`RigidBody3D`) into your **Finger Jar**.
  - **Between Rounds**: Pull fingers out of the Finger Jar and reattach them onto your **Left Hand**.
- **Volumetric PSX/PS2 Presentation**: Hanging caged overhead lamp with procedural dusty volumetric spotlight cone, PS2-sculpted anatomical hands, 15-bit color crush + 4×4 Bayer ordered dithering, vertex snapping, hit-stop freeze frames, and trauma camera shake.
- **Models & Textures**: All 8 low-poly models (`.glb` + `.obj`) + labeled 1024×1024 UV templates in `assets/uv_templates/`, paired with custom PSX photographic textures in `assets/textures/`.
