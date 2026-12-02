# CHOPPING BLOCK — ChatGPT PSX Texture Drop-In Folder

No AI textures are included in this repo by design. Follow this workflow to generate authentic, crunchy real-life PSX textures and drop them straight into Godot 4:

## Workflow (2 Minutes per Model)

1. Open any UV template from `assets/uv_templates/`:
   - `desk_uv_template.png`
   - `hand_modular_uv_template.png`
   - `severed_finger_uv_template.png`
   - `finger_jar_uv_template.png`
   - `overhead_lamp_uv_template.png`

2. Paste the PNG into ChatGPT with a prompt like:
   > *"Paint a gritty, low-resolution PS1/PSX photographic texture directly onto this exact UV template. Keep every painted surface strictly inside its UV island boundaries, match the labeled parts (e.g. scarred dark wood tabletop, pale bruised skin & dirty fingernails, dark severed flesh/bone stump, dusty glass & rusted tin lid, chipped dark enamel lamp shade), and remove all text labels and white wireframes."*

3. Save the generated image right here in `assets/textures/` using the **exact filename** below:
   - `desk_albedo.png`
   - `hand_modular_albedo.png` *(used for both Player & Enemy — Enemy gets an automatic dark/ashy tint!)*
   - `hand_enemy_albedo.png` *(optional: if present, overrides Enemy hand texture separately!)*
   - `severed_finger_albedo.png`
   - `finger_jar_albedo.png` *(maps onto both the glass grime & metal screw lid)*
   - `overhead_lamp_albedo.png`

4. Switch back to Godot 4 and hit **Play (F5)**!
   - `scripts/psx_material_helper.gd` automatically detects any PNG placed here and applies it with **Nearest-Neighbor (pixelated PSX) filtering** and vertex snapping.
   - Tip: In Godot's **Import** dock for each texture, you can also set `Compress -> Mode: Lossless` and uncheck `Mipmaps -> Generate` for razor-sharp PS1 texels.
