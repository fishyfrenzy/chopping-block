# CHOPPING BLOCK — Round 2 ChatGPT Texture Handoff (2 New Models!)

> **Good news first:** The upgraded PS2-sculpted Player & Enemy hands (both Left & Right!) reuse your existing `hand_modular_albedo.png` and `hand_enemy_albedo.png` automatically — **no need to regenerate the hands!**
>
> We only need **2 NEW 1024×1024 textures** for the new interactive finger-chopping gameplay:
> 1. **`cleaver_albedo.png`** — Butcher's chopping cleaver
> 2. **`chopping_block_albedo.png`** — Raised butcher's chopping slab with iron straps sitting center-desk
>
> **How to use:** Upload `00b_round2_models_3d_preview.png`, `06_cleaver_uv_template.png`, and `07_chopping_block_uv_template.png` into your existing ChatGPT thread (so it remembers the exact same PS1/PSX photographic art style!) and paste this brief.

---

## RULES (SAME AS ROUND 1 — KEEP EVERYTHING COHESIVE!)

1. **Exact 1:1 Square Alignment (`1024×1024`):** Stay strictly inside every island's exact pixel position from the uploaded UV template.
2. **ZERO Overlays Left Behind:** Completely remove all text labels, black label boxes, white wireframes, and grid lines.
3. **10–15px Edge Bleed:** Extend each island's painted material color slightly beyond its border into the dark background so UV seams never show black lines.
4. **Flat Diffuse / Albedo Lighting:** Real-life weathered PS1/PSX photographic grit (matching `desk_albedo.png` and `finger_jar_albedo.png`). Subtle crevice grime & patina, **NO** harsh directional spotlight glare or 3D perspective renders.
5. **Generate One Texture at a Time:** Generate Texture 7 (`cleaver_albedo.png`) first, wait for approval, then generate Texture 8 (`chopping_block_albedo.png`).

---

## TEXTURE 7 — `cleaver_albedo.png`
- **Reference UV:** `06_cleaver_uv_template.png`
- **Save As:** `assets/textures/cleaver_albedo.png`
- **UV Islands & Material Details:**
  - **`CLEAVER BLADE LEFT` (top wide panel) & `CLEAVER BLADE RIGHT` (middle wide panel):**
    - Heavy, weathered, carbon-steel butcher's cleaver blade.
    - **Upper 80% (main blade body):** Darkened hammered gunmetal / aged steel (`#6E7276` → `#45484C`) covered in fine horizontal honing scratches, mottled dark orange-brown rust pits near the top spine, and **smeared dried dark-crimson bloodstains** splattered up from the bottom cutting edge. Paint a small dark circular hanging-hole illusion near the top-front corner (top-left on `BLADE LEFT`, top-right on `BLADE RIGHT`)!
    - **Bottom 20% bevel strip (below the horizontal wireframe line):** Slightly brighter honed dull-silver sharp cutting edge (`#A8ACB0`) with fine vertical grinding marks and wet/dried crimson smudges right along the blade edge.
  - **`BLADE SPINE & EDGE` (bottom-left 4 strips):** Thick dark hammered oxidized iron spine & front/heel blade edges matching the blade steel.
  - **`WOOD HANDLE (WRAP)` (bottom-center):** Aged, grease-darkened walnut/oak butcher's knife handle wood (`#5A3924`) with worn grain, dark sweat patina, and 3 tarnished brass/iron handle rivets along the side.
  - **`METAL BOLSTER & POMMEL` (bottom-right):** Tarnished, scratched dark iron bolster collar (top strip) and riveted octagonal metal pommel cap (bottom octagon).

---

## TEXTURE 8 — `chopping_block_albedo.png`
- **Reference UV:** `07_chopping_block_uv_template.png`
- **Save As:** `assets/textures/chopping_block_albedo.png`
- **UV Islands & Material Details:**
  - **`CHOPPING BLOCK TOP (HERO)` (large top panel):** Thick, heavily abused **end-grain butcher's chopping slab** — slightly warmer/lighter weathered timber than the dark desk beneath it (`#7D5436` → `#4E321E`) so it pops clearly under the overhead spotlight! Dense cross-hatched deep cleaver chop gouges, splintered pale-wood hack marks concentrated across the center, and soaked-in dark crimson/brownish dried bloodstains around the chopping zone.
  - **`SIDE WOOD FRONT / BACK` & `SIDE WOOD LEFT / RIGHT` (middle row):** Thick vertical butcher-block timber grain slabs with aged grease darkening near the top rim and grime along the base.
  - **`IRON STRAPS & RIVETS` (bottom-left 4 panels):** Hammered, rusted dark wrought-iron reinforcement strap bands (`#3E4044` with mottled rust `#66361E`) featuring chunky iron bolt heads / rivets spaced evenly along the band.
  - **`UNDERSIDE` (bottom-right):** Dark unfinished matte wood.

---

## READY-TO-SEND TRIGGER MESSAGE FOR CHATGPT

> *"Using the exact same gritty PS1/PSX photographic style from Round 1, generate **Texture 7 (`cleaver_albedo.png`)** at 1024×1024 matching `06_cleaver_uv_template.png` pixel-for-pixel (no labels or wireframes, with edge bleed). Wait for my approval before generating Texture 8 (`chopping_block_albedo.png`)."*
