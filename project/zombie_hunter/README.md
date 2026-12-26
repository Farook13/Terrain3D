# Ravenwood — Zombie Hunter

A complete, playable first-person zombie survival game built on **Terrain3D**
for Godot 4.6. Everything is generated at runtime — the 1 km night-time valley,
the ruined town, every prop, sound effect, zombie and pickup — so there are no
model files to install. Your generated artwork (building wall, road asphalt,
car paint, flames) is wired into the materials and used automatically when
Godot has imported it; procedural fallbacks take over if a PNG is missing.

## Quick start

1. **Install the Terrain3D binaries (one time).** This repository ships the
   addon's source only — `project/addons/terrain_3d/bin/` is empty.
   Download the Terrain3D `v1.1.0-stable` release from
   <https://github.com/TokisanGames/Terrain3D/releases>, unzip it, and copy its
   `bin/` folder into `project/addons/terrain_3d/bin/`.
   (Or build the extension from source with `scons` — see the repo root README.)
2. Open **`project/project.godot`** in Godot **4.6 or newer**.
3. Press **Play (F5)**. The main scene is already set to
   `res://zombie_hunter/ZombieHunter.tscn`, so the game starts directly.
   You can also open that scene and press **F6 (Run This Scene)**.
4. Wait for the loading bar to finish (the terrain and town are generated on
   the first run — this takes a few seconds), then click **BEGIN** or press
   **Enter**.

> To go back to the original Terrain3D tech demo, set
> Project → Project Settings → Application → Run → Main Scene back to
> `res://demo/Demo.tscn`.

## Controls

| Input | Action |
| --- | --- |
| **W A S D** | Move |
| **Mouse** | Look |
| **Hold LMB** | Fire |
| **R** | Reload |
| **1** / **2** | Shotgun / Pistol |
| **Q** or **mouse wheel** | Switch weapon |
| **Shift** (moving forward) | Sprint — loud! |
| **Ctrl** or **C** | Crouch — slow and quiet |
| **Space** | Jump |
| **F** | Flashlight on/off |
| **Esc** | Pause / release mouse |

## How to play

- **Survive the waves.** Each night wave sends more zombies, including fast
  **runners** (wave 2+) and huge **brutes** (wave 4+). Clear a wave to score a
  bonus and earn a short resupply break.
- **Aim for the head** — headshots deal triple damage and are worth extra score.
- **Sound attracts the dead.** Gunfire, sprinting and landing hard all make
  noise. Crouch-walking is nearly silent. Zombies that hear you investigate;
  zombies that see you (especially in your flashlight beam) chase.
- **Grab glowing pickups** — green boxes give shotgun shells or pistol ammo,
  white boxes with a red cross restore health. Brutes always drop loot.
- **Shoot the red barrels.** Fuel barrels explode, take out crowds, and can
  chain-detonate nearby barrels.
- **Use the safehouse.** The fortified house south-west of the crossroads
  (follow the green **SAFE** marker on your compass) has a watchtower,
  sandbags, a fire barrel and supply caches. It's the calmest place on the map
  between waves.

### Places to explore

Church and graveyard on the north hill (zombies rise from the graves) ·
gas station south-east · barn and silo in the north-east fields · the quarry
in the south-east rim · the dark pond to the west · the town crossroads with
its flickering street lamps (**F** helps — some lamps are faulty).

## What's inside

| File | What it does |
| --- | --- |
| `ZombieHunter.tscn` | The main scene (one Node3D + main script). |
| `src/ZombieHunter.gd` | Builds the world: sky/moon/fog, Terrain3D landscape, town placement, nature scatter, pickups, explosions, decals, flickering lights. |
| `src/ZHWorldHeight.gd` | The deterministic 1 km heightfield (roads, cemetery hill, pond basin, quarry, mountain rim). |
| `src/ZHMaterials.gd` | Shared materials + procedural textures; loads the generated PNGs in `textures/` when present. |
| `src/ZHPropFactory.gd` | Procedural props: houses, church, barn, cars/trucks, lamps, fences, watchtower, barrels, pickups and more. |
| `src/PlayerHunter.gd` | First-person hunter: movement, shotgun/pistol, flashlight, stamina, noise. |
| `src/Zombie.gd` | Shamblers, runners and brutes with sight/hearing, chasing, attacks and procedural animation. |
| `src/WaveManager.gd` | Wave director: spawn pacing, variants, scoring, intermissions. |
| `src/HUD.gd` | Title/loading screen, crosshair, health/ammo, compass, banners, pause and death screens. |
| `src/ZHAudioSynth.gd` | All sound effects synthesized in code (gunshots, groans, wind, explosions…). |

Reference art (not used in-game): `ravenwood_environment.png` (the target look)
and `textures/zombie.png` (zombie concept). The demo's PBR ground/rock textures
and rock models under `project/demo/` are reused for terrain and boulders.

## Tuning the game

Everything is numbers in code — no editor scene editing needed:

- **Town layout:** house/prop positions in `_build_town()` in `ZombieHunter.gd`.
- **Terrain shape:** plateaus and roads in `ZHWorldHeight.gd`.
- **Difficulty:** wave size, spawn pacing, variant mix and scoring in
  `WaveManager.gd`; zombie stats in `Zombie.gd`; weapon stats in
  `PlayerHunter.gd`.
- **Atmosphere:** fog, moonlight and lamp flicker in `ZombieHunter.gd`
  (`_build_environment()` and `_process()`).

## Troubleshooting

- **Black screen / Terrain3D errors:** the extension binaries are missing —
  see step 1 of Quick start. Godot must be 4.6+.
- **Magenta or missing textures:** let Godot finish importing the PNGs in
  `textures/` (first editor scan), then run again. Procedural fallbacks cover
  most surfaces meanwhile.
- **Stutter on first load:** normal — the heightmap, 3,000+ grass tufts and
  ~160 trees are generated once at startup behind the loading screen.
- **Mouse won't capture:** click BEGIN / press Enter after loading; Esc frees
  the mouse, click the window to recapture.
