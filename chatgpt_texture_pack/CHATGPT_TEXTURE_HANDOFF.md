# CHOPPING BLOCK — ChatGPT PSX Texture Production Handoff

> **How to use this document:**
> 1. Upload all 6 reference PNGs from `chatgpt_texture_pack/` into ChatGPT (`00_models_3d_preview.png` + `01` through `05` UV templates).
> 2. Paste this entire document into ChatGPT.
> 3. Ask ChatGPT to generate the textures **one by one** (Texture 1 → Texture 6) at **1024×1024 (1:1 square)** PNG so every UV alignment stays razor-accurate.
> 4. Save each output image into `assets/textures/` in the Godot repo using the exact filename listed below. Godot loads them automatically with nearest-neighbor PSX filtering!

---

## ROLE & MISSION FOR CHATGPT

You are the **Texture Artist** for **CHOPPING BLOCK**, a dark, grimy **PS1/PSX-style 3D roguelike Rock-Paper-Scissors tabletop game** in Godot 4 inspired by *Buckshot Roulette*, *CloverPit*, *Silent Hill 1*, and *Resident Evil*.

You have been given:
- **`00_models_3d_preview.png`**: 3D silhouette & shared color palette reference sheet for all 5 models.
- **`01_desk_uv_template.png`** through **`05_overhead_lamp_uv_template.png`**: Exact **1024×1024** non-overlapping UV maps for the 5 low-poly 3D meshes.

Your job is to paint **photographic, gritty, real-life PS1/PSX-era diffuse/albedo texture maps** directly onto those exact UV templates so the finished PNGs can be dropped straight into Godot 4 without editing.

---

## GLOBAL ART DIRECTION (KEEP ALL 5 TEXTURES COHESIVE)

- **Look & Era:** Late-90s / PS1 photographic realism (think *Buckshot Roulette* & *Silent Hill 1*): real scanned/photographed weathered wood, pale flawed human skin, dried grime, rusted tin, foggy glass, chipped dark industrial enamel.
- **Tactile & Crunchy:** Crisp surface grain, micro-scratches, stains, pores, knuckle creases, chipped paint, and subtle PS1-era grit (slightly noisy, matte, lived-in — **NOT** glossy modern plastic, **NOT** cartoony/cel-shaded, **NOT** clean vector art).
- **Color Palette (Match `00_models_3d_preview.png`):**
  - Scarred Dark Wood: `#4C301E` → `#2B1A10`
  - Player Skin (cold pale warm-beige): `#C0927A` → `#9E715D`
  - Enemy Skin (optional separate texture — bruised ashy pallor): `#807A80` → `#5E5860`
  - Dried Blood / Severed Stumps: `#761618` → `#3D0A0B` (with tiny pale bone cross-section hint `#D4C3AD`)
  - Dusty Glass / Rusted Tin Lid: `#869A92` / `#786855` with rust `#5C341E`
  - Chipped Dark Enamel Lamp: `#343C38` outer, dirty off-white `#BEB29A` inner
  - Warm Tungsten Bulb: `#F4C66C`

---

## CRITICAL TECHNICAL UV RULES (DO NOT VIOLATE)

1. **Exact 1:1 Square Alignment (`1024×1024`):**
   - Every painted region MUST stay in the **exact pixel position and proportion** of its corresponding colored box/island on the uploaded UV template. Do NOT rearrange, resize, rotate, or re-pack islands.
2. **ZERO Overlays Left Behind:**
   - Completely **remove all text labels**, black label rectangles, white triangle wireframes, colored border boxes, and background grid lines. The output must be a pure, clean 2D game texture sheet.
3. **Edge Bleed / Margin Padding (IMPORTANT):**
   - Extend each island's painted material **10–15 pixels beyond its boundary** into the dark gap around it (seamless bleed/dilation) so UV seams never pick up black background lines on the 3D mesh. Fill remaining unused space with a muted dark matching base tone.
4. **Flat Diffuse / Albedo Lighting Only:**
   - Godot 4 lights these models in real time with a harsh overhead swaying spotlight and real-time shadows.
   - Paint **flat, evenly lit diffuse textures** with subtle baked **ambient occlusion / crevice grime** (knuckle folds, wood cracks, jar rim grime, lid ridges).
   - **DO NOT** bake strong directional spotlight highlights, hard drop shadows, or 3D perspective/isometric renders into the texture.
5. **One Texture Per Image Generation:**
   - Generate **one** 1024×1024 texture map per response when requested so UV accuracy stays 100% locked.

---

## TEXTURE SPECIFICATIONS (GENERATE IN ORDER)

### Texture 1 — `desk_albedo.png`
- **Reference UV:** `01_desk_uv_template.png`
- **Save As:** `assets/textures/desk_albedo.png`
- **UV Islands & Material Details:**
  - **`TABLETOP TOP` (large top rectangle):** Heavy, scarred dark butcher-block / oak wood planks running horizontally left-to-right. Deep knife/cleaver chop marks and worn pale scratches concentrated near the center (the "chopping block" play zone), faint dark dried ring-stains (where the jar sits on the left), and aged murky brownish-crimson stains soaked into the wood grain near the center. Subtle darkening around the outer edges.
  - **`TABLETOP FRONT / BACK EDGE` & `TABLETOP LEFT / RIGHT EDGE`:** Dark end-grain & chipped wooden slab edges matching the tabletop wood tone, slight edge wear.
  - **`APRON FRONT / BACK` & `APRON SIDES`:** Slightly darker weathered wood frame planks with subtle grime along the top shadow seam.
  - **`TABLE LEGS (4X)`:** Vertical dark wood grain on all 4 leg strips, slightly scuffed and dustier near the bottom.
  - **`UNDERSIDE`:** Very dark matte unfinished wood.

---

### Texture 2 — `hand_modular_albedo.png` *(Player Hand — also works as base for Enemy)*
- **Reference UV:** `02_hand_modular_uv_template.png`
- **Save As:** `assets/textures/hand_modular_albedo.png`
- **UV Islands & Material Details:**
  - **`PALM BACK (TOP)` (top-left):** Gritty, realistic low-res photographic pale-warm human hand back. Subtle visible knuckles along the top edge, faint veins, skin pores, slight grime/scuffing across the skin.
  - **`PALM UNDERSIDE` (top-center):** Slightly paler, pinkish-beige worn palm skin with realistic palm creases, calluses, and subtle dirt tucked into the lines.
  - **`WRIST / FOREARM` (top-right):** Continuation of weathered skin transitioning near the top edge into a dark, faded, frayed charcoal/brown sleeve cuff fabric (or bruised wrist skin).
  - **`PALM SIDES & KNUCKLES` (middle horizontal strip):** Matching pale skin tone with subtle reddish-brown knuckle shading.
  - **`THUMB`, `INDEX`, `MIDDLE`, `RING`, `PINKY` (5 vertical strips):** Realistic cylindrical skin wraps for each finger. Horizontal darker knuckle crease bands across the middle of each strip (upper half = proximal phalanx, lower half = distal phalanx), slight dirt/callus wear, and matching fingertip skin pad on the small hexagon at the bottom of each strip.
  - **`FINGERNAILS (5X)` (bottom-left):** 5 slightly yellowed, dirty, realistic matte fingernails with subtle pale cuticle crescents and faint grime under the tips.
  - **`SEVERED STUMPS (5X)` (bottom-right):** Raw dark crimson severed flesh wraps (top strips) and gruesome low-res PSX cross-section caps (5 bottom hexagons): dark coagulated red muscle tissue with a small pale off-white bone dot right in the center of each hexagon.

---

### Texture 3 — `severed_finger_albedo.png`
- **Reference UV:** `03_severed_finger_uv_template.png`
- **Save As:** `assets/textures/severed_finger_albedo.png`
- **UV Islands & Material Details:**
  - **`FINGER SKIN (WRAP)` (large left rectangle):** Photographic PS1-style weathered severed finger skin matching `hand_modular_albedo.png` (slightly paler/colder and faintly bruised near the top/base edge where it was severed). Clear horizontal knuckle wrinkles across the center band, subtle skin grain and smudges of dried blood near the severed top edge.
  - **`FINGERNAIL` (top-right):** Slightly yellowed, weathered fingernail with pale moon cuticle and tiny grime at the edge.
  - **`FINGERTIP` (middle-right):** Matching pale skin pad with faint fingerprint/creased skin texture.
  - **`SEVERED BASE (BONE/FLESH)` (bottom-right):** Dark crimson severed meat cross-section filling the octagon, with a crisp pale-ivory severed bone ring/dot centered in the middle.

---

### Texture 4 — `finger_jar_albedo.png`
- **Reference UV:** `04_finger_jar_uv_template.png`
- **Save As:** `assets/textures/finger_jar_albedo.png`
- **Note on Shader:** In Godot, `Jar_Glass` uses a translucent Fresnel glass shader (`psx_glass.gdshader`) that multiplies with this texture, while `Jar_Lid` uses an opaque metal PSX shader. So keep the **glass islands bright & softly dirty** (pale dusty sea-green/grey so the jar stays transparent and readable!), and make the **metal lid islands richly rusted & gritty**.
- **UV Islands & Material Details:**
  - **`JAR GLASS OUTER` & `JAR GLASS INNER` (left panels):** Pale dusty translucent-feeling glass surface (`#C8D6D0` base) with subtle smudges, greasy fingerprints, faint water-mineral streaks, and faint murky grime near the bottom. Keep it light in value so the glass doesn't turn dark/opaque!
  - **`JAR BASE` (bottom-left):** Pale cloudy thick glass bottom discs with subtle dust rings.
  - **`METAL LID TOP` (top-right):** Aged, dented galvanized tin mason-jar lid disc (`#827462`) with concentric stamped lid ridges, scratches, and mottled dark orange-brown rust patches around the edge.
  - **`METAL LID RIM` (middle-right):** Corrugated vertical knurled/ribbed tin screw-cap band with rust and dark grime settled in the vertical grooves.
  - **`METAL LID UNDERSIDE` (bottom-right):** Darker tarnished tin underside with a faded reddish-brown rubber sealing ring around the rim.

---

### Texture 5 — `overhead_lamp_albedo.png`
- **Reference UV:** `05_overhead_lamp_uv_template.png`
- **Save As:** `assets/textures/overhead_lamp_albedo.png`
- **UV Islands & Material Details:**
  - **`LAMP SHADE OUTER` (top-left):** Dark industrial forest-charcoal / weathered dark olive-slate metal enamel (`#303834`) with chipped paint flecks showing rusted dark iron underneath, dust streaks, and burnt grime near the top collar.
  - **`LAMP SHADE INNER` (middle-left):** Dirty, heat-yellowed off-white reflective enamel (`#C8BEA4`) with soot darkening near the top socket and faint rust spots along the lower rim.
  - **`CORD & SOCKET` (top-right):** Frayed matte black braided cloth electrical cord transitioning into grimy dark gunmetal/brass lamp socket metal at the bottom strip.
  - **`WIRE CAGE` (middle-right):** Aged, tarnished, slightly rusted dark iron wire metal bars.
  - **`GLOWING BULB` (bottom horizontal bar):** Warm frosted amber-cream glass bulb (`#FFE29C` → `#F4B858`) with a subtle glowing hot-white filament band across the middle.

---

### Texture 6 (OPTIONAL BONUS) — `hand_enemy_albedo.png`
- **Reference UV:** `02_hand_modular_uv_template.png` *(same UV layout as Texture 2!)*
- **Save As:** `assets/textures/hand_enemy_albedo.png` *(Godot automatically uses this exclusively for the Enemy's hand if present!)*
- **UV Islands & Material Details:**
  - Same exact UV alignment as Texture 2, but unmistakably unsettling and distinct across the table: **corpse-pale / bruised ashy-grey skin** (`#8A848B`), darker purple-black bruised knuckles, dirtier cracked dark nails, faint stitched scars across the back of the palm, and a tattered pitch-black sleeve cuff at the wrist.

---

## READY-TO-SEND TRIGGER MESSAGE (COPY & PASTE AFTER THIS BRIEF)

> *"Acknowledge that you understand the UV alignment, zero-label, edge-bleed, and flat PSX albedo rules. Then start by generating **Texture 1 (`desk_albedo.png`)** at 1024×1024 matching `01_desk_uv_template.png` exactly. Wait for my approval before generating Texture 2."*
