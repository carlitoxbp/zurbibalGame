# Freshwater Angler — Low-Poly 3D Pack (v1.0)

by **LM Scenova Studios**

20 low-poly, flat-shaded 3D models for freshwater fishing games: a small flat-bottom aluminium boat with an outboard motor and oars, six freshwater fish with clearly different silhouettes, fishing gear (rod, landing net, cooler with a hinged lid, tackle box, fish trap, bobber and lure) and a modular wooden pier on a 2 m grid. Made for cozy fishing games, lake and river survival, exploration and retro / PSX horror.

## What's inside

- **Modular pier** — 4 models
- **Boat** — 3 models
- **Fishing gear** — 7 models
- **Freshwater fish** — 6 models

## Folders

| Folder | Contents |
|---|---|
| `exports/glb/` | One `.glb` per model (palette texture embedded). Recommended for Godot, three.js, Blender. |
| `exports/fbx/` | One `.fbx` per model + `palette.png` next to them. Recommended for Unity / Unreal. |
| `exports/obj/` | One `.obj` + `.mtl` per model + `palette.png`. |
| `blend/` | Source `.blend` per model (Blender 5.2, palette packed). |
| `textures/` | `palette.png` (shared color atlas) and `palettes/` with 4 ready-made color palettes. |
| `previews/` | A preview image of every model (`SM_*.jpg`). |

## Technical details

- **Scale:** real-world, 1 unit = 1 meter.
- **Orientation:** Z-up in Blender; the GLB/FBX exports use the standard Y-up conversion. The front of every model faces −Y in Blender (bow of the boat, head of every fish, tip of the rod).
- **Pivots:**
  - **Modular pier** — on the 2 m grid, centre of the tile, deck top at height 0 (modules snap every 2 m); mooring post: centre of its base plate; tyre fender: its hanging point.
  - **Boat** — boat: centre at the waterline (Z = 0 is the flotation line); oar: hand grip; outboard motor: the transom clamp / swivel point, rotate around Z to steer.
  - **Fishing gear** — rod and landing net: hand grip; cooler, tackle box and fish trap: centre of the base; bobber: its equator (the waterline when floating); lure: centre of the body.
  - **Freshwater fish** — centre of the body on the body axis; every fish faces −Y, ready for vertex-wave swim shaders.
- **Polycount:** 140 – 552 triangles per model, 6,068 for all 20. Flat shading (no smoothing), no n-gons, closed meshes.
- **Materials:** one shared material, `M_Palette`, with a 256 × 256 color atlas (`palette.png`) — every face samples one 32 px color cell. One draw call per model.
- **Movable part:** the cooler lid (`SM_Gear_Cooler_Lid`) is a child object with its pivot on the rear hinge — rotate it around its local X axis (negative angle) to open it.
- **Pier kit:** 2 × 2 m modules, deck top at height 0, pilings 2 m below the deck. The junction is open on all four sides, so it works as a corner, a T or a cross; place the outboard motor on the boat at (0, 1.62, 0.35).

## Import tips

- **Palette texture:** use **nearest / point** filtering for `palette.png` (and avoid strong texture compression) so the colors stay crisp.
- **Godot 4:** drop the `.glb` files into your project; set the palette texture filter to Nearest.
- **Unity:** import the `.fbx` files together with `palette.png`. Set it to Filter Mode = Point and Compression = None.
- **Unreal Engine:** import the `.fbx` files and set the palette texture filter to Nearest.
- **Water inside the boat:** the hull floor sits about 7 cm below the waterline, like a real boat. A flat water plane will show through the floor — use a depth mask / stencil inside the hull, or a water shader that skips the boat's interior.
- **Color palettes:** `textures/palettes/` has 4 palettes with the same layout — `palette_default.png`, `palette_night.png`, `palette_pastel.png` and `palette_retro.png` (PS1-style 15-bit colors). Replace `palette.png` with any of them to recolor every model at once.

## Model list

### Modular pier

| File | Model | Size W × D × H (m) | Tris |
|---|---|---|---|
| `SM_Pier_Straight` | Pier walkway (straight, 2 × 2 m) | 2.00 × 2.00 × 2.00 | 236 |
| `SM_Pier_CornerT` | Pier junction (corner / T / cross) | 2.00 × 2.00 × 2.28 | 292 |
| `SM_Pier_BollardRope` | Mooring post with rope | 0.62 × 0.33 × 0.67 | 316 |
| `SM_Pier_TireFender` | Tyre fender | 0.66 × 0.26 × 0.99 | 300 |

### Boat

| File | Model | Size W × D × H (m) | Tris |
|---|---|---|---|
| `SM_Boat_FlatBottom` | Flat-bottom aluminium boat | 1.32 × 3.23 × 0.53 | 552 |
| `SM_Boat_Oar` | Wooden oar | 0.15 × 2.16 × 0.05 | 140 |
| `SM_Boat_OutboardMotor` | Outboard motor | 0.28 × 0.89 × 1.14 | 484 |

### Fishing gear

| File | Model | Size W × D × H (m) | Tris |
|---|---|---|---|
| `SM_Gear_FishingRod` | Spinning rod with reel | 0.10 × 2.22 × 0.15 | 458 |
| `SM_Gear_LandingNet` | Landing net | 0.46 × 1.48 × 0.39 | 242 |
| `SM_Gear_Cooler` | Cooler (hinged lid) | 0.69 × 0.42 × 0.41 | 244 |
| `SM_Gear_TackleBox` | Tackle box | 0.41 × 0.25 × 0.33 | 216 |
| `SM_Gear_FishTrap` | Fish trap | 0.42 × 0.86 × 0.46 | 356 |
| `SM_Gear_Bobber` | Bobber | 0.07 × 0.07 × 0.15 | 156 |
| `SM_Gear_LureHook` | Crankbait lure with hook | 0.04 × 0.12 × 0.09 | 260 |

### Freshwater fish

| File | Model | Size W × D × H (m) | Tris |
|---|---|---|---|
| `SM_Fish_Trout` | Trout | 0.12 × 0.45 × 0.16 | 270 |
| `SM_Fish_LargemouthBass` | Largemouth bass | 0.17 × 0.54 × 0.23 | 308 |
| `SM_Fish_Catfish` | Catfish | 0.34 × 0.70 × 0.20 | 344 |
| `SM_Fish_Perch` | Perch | 0.09 × 0.29 × 0.20 | 282 |
| `SM_Fish_Pike` | Pike | 0.12 × 0.71 × 0.16 | 294 |
| `SM_Fish_Carp` | Carp | 0.14 × 0.57 × 0.25 | 318 |

## Changelog

- **v1.0** — first release (20 models).

## License

✦ Use and modify the assets in personal and commercial projects. Credit is optional.

✦ Do not resell or redistribute the assets, even modified.

Full terms in `LICENSE.txt`.

## Credits

Made by **LM Scenova Studios**. Thank you for supporting independent asset makers!
