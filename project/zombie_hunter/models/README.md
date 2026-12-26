# Drop your 3D models here

Send model files to the assistant in chat (attach button / drag-and-drop),
exactly like the texture pack. The assistant will place them here, optimise
them for phones, wire them into the game, and republish the same link.

## Best format (in order)

1. **`.glb`** — single file, textures embedded. Best for phones. ✅
2. **`.gltf` + textures** — zip the `.gltf` together with its `.png` textures.
3. **`.obj` + `.mtl` + textures**, or **`.fbx`** — works, will be converted.
4. `.blend` alone does NOT work — export to glTF from Blender first
   (File → Export → glTF 2.0, format *glBinary (.glb)*).

## What to send for each thing

| Model | Must-haves | Nice to have |
|---|---|---|
| Car | `.glb`, roughly real size (about 4–5 m long) | separate wheels are a bonus |
| Zombie | `.glb`, **rigged with bones**, standing on the ground (feet at origin) | animation clips named `walk` / `run` / `attack` / `hit` / `death` — or just tell me which clip is which |
| Building / house | `.glb`, ground floor at y=0 | door/window details already modelled |
| Lamp post, tree, props | `.glb` | — |

## Size limits for a smooth phone game

- Keep each model under ~20 MB (smaller is better; the assistant will compress).
- Aim for under ~30k triangles per car/building, under ~15k per zombie.
- Textures inside the `.glb` at 1024px or less are plenty.

## Where to get free models (no experience needed)

- **kenney.nl** — free game asset packs (cars, buildings, props), `.glb`/FBX inside zips
- **poly.pizza** — free low-poly `.glb` downloads (cars, zombies, furniture)
- **quaternius.com** — free animated characters (zombie-style rigs) and props
- **sketchfab.com** — filter by *Downloadable* + *Free*; download the **glTF (.glb)** option

## After you send a model

1. Assistant optimises it (texture resize/compression, triangle trim if heavy)
2. Replaces the matching placeholder in the game (boxy car → your car, etc.)
3. Fixes scale, spin/rotation, colliders and colours to match the town
4. Publishes the updated game at the same link — you just reopen it
