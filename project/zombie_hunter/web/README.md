# Ravenwood web build — modular architecture

Night-wave FPS (Three.js) for Android browsers, refactored from one giant
inline script into modules. The phone link serves a single assembled file
(`project/zombie_hunter/index.html`) because htmlpreview can only serve one
HTML file; `web/tools/build.mjs` assembles it from the modular sources below.
All large assets stay **external** and stream via `src/assets/manifest.json`.

## Layout

```
project/zombie_hunter/
  index.html                     assembled single-file build (mobile link)
  android3d/template.html        shell: CSS, HUD DOM, overlays, placeholders
  android3d/game.js              core: renderer, town, zombies, waves, weapons
  web/
    tools/build.mjs              assembler (template + three + modules + game)
    src/
      hud/crosshair.js           dynamic shotgun crosshair + hitmarker
      world/uv-materials.js      world-scale UV material variants (walls, well)
      weapons/shotgun.js         pellet spread cone math
      physics/fixed-step.js      clamped 60 Hz fixed loop + capsule helpers
      audio/audio-bus.js         Master/SFX/Foley/Ambience bus mixer
      assets/manifest.json       external pack list, sizes, CDN bases
      assets/manifest-loader.js  manifest fetch + URL resolution (soft-fail)
```

Build: `node web/tools/build.mjs` (needs Three.js r149 min build and the
small photo-texture JSON; both paths overridable by env — see the tool).

## HUD (fixed from the portrait screenshot)

- One CSS-grid top bar (`#hudTop`): `minimap+vitlas | compass | wave/score/ammo | pause`
  with explicit tracks, `min-width: 0`, `overflow: hidden` and tabular numbers,
  so WAVE can never overlap SCORE/SHOTGUN again (portrait + landscape rules).
- Compass is a pure centre column, separated from the right telemetry cards.
- Touch controls dock bottom-right as a thumb arc (RELOAD/GUN, LIGHT/JUMP,
  CROUCH beside a compact FIRE) with `env(safe-area-inset-*)` padding — the
  centre viewport is never blocked. Left thumb = move stick, right side drag = look.
- Centre dot replaced by a 4-tick crosshair whose gap kicks on fire, relaxes
  with recovery, and opens while moving/sprinting (`CrosshairUI`).

## Rendering / textures

- ACES Filmic, PCFSoft shadows, hemisphere+moon fill, exponential fog
  (density tuned so town edges blend), PMREM night environment for reflections.
- Street lamps get additive volumetric-style light cones that flicker with
  faulty lamps; muzzle flash uses one throttled, short-lived point light.
- Wall/well stretching fixed with world-scale UV variants: material clones
  whose map/normal/roughness repeats derive from real surface size
  (`UVMaterials.wallVariant`, 6 tiles around the well cylinder).
- Roadmap for streamed packs: KTX2/Basis `MeshStandardMaterial` slots
  (map/normal/roughness/ao/emissive) and triplanar for hero walls, loaded
  through `manifest-loader.js` with the procedural PBR maps as fallback.

## Physics / gunplay

- Gameplay integrates on a clamped fixed 60 Hz loop (`FixedLoop`): identical
  simulation at 60/90/120 Hz screens, no spiral-of-death.
- Capsule player: exponential crouch eye-height interpolation, circle-vs-AABB
  colliders for buildings/pumps, circle colliders for pillars/lamps/well/
  watchtower, 120 ms coyote time. Rapier3D (or cannon-es) can replace
  `collideCircle` behind the same `onStep` callback later.
- Shotgun: 7-pellet raycast cone with triangular spread (widens with
  recoil/movement), distance falloff, headshot ×3, tracers, ejecting brass
  particles, mobile aim-assist snap when LOS is clear.

## Audio

- Bus mixer: Master → compressor → destination, with SFX / Foley / Ambience
  sub-buses (`AudioBus`). Per-sound cooldowns and ±8 % pitch jitter stop
  machine-gun retrigger; zombie groans are stereo-panned + distance-attenuated
  from relative bearing. Footsteps are surface-filtered (asphalt thud vs dirt).
- Streamed packs (below) replace synth one-shots when hosted; synth remains
  the zero-asset fallback.

## External asset packs (~1 GiB budget, NOT embedded)

Host suggestion: one GitHub Release (`zombie-assets-v1`, files up to 2 GB)
plus jsDelivr GitHub CDN for files < 20 MB; GitHub LFS is the alternative for
versioned GLB/KTX2 sources. Total below = 1,050,673,152 bytes (~1002 MiB).

| Pack | Size | Contents | Fallback if CDN fails |
|---|---|---|---|
| `core-pbr-textures` | 256 MiB | KTX2 wall/asphalt/concrete/stone/wood/rust/car-paint/bark-skin-cloth/ground atlases (map+normal+rough+ao) | procedural canvas PBR (current look) |
| `town-props-architecture` | 340 MiB | glTF houses/gas/church, rusty vehicles, lamps/signs, cemetery/watchtower, vegetation, safehouse kit (LOD0/1/2, meshopt) | built-in low-poly town |
| `characters-zombie-rigs` | 204 MiB | Skinned shambler/runner/brute + idle/walk/run/attack/hit/death clips | articulated box rigs |
| `audio-packs` | 144 MiB | OGG shotgun/pump/reload, pistol, surface footsteps, wind ambience, zombie vocals, stingers/explosions | WebAudio synth through AudioBus |
| `vfx-weather-ui` | 58 MiB | Fire/smoke atlas, rain/fog cards, muzzle sprites, HUD font/icons | procedural sprites + CSS HUD |

Manifest: `src/assets/manifest.json` (`baseUrl` = CDN, `releaseBaseUrl` =
GitHub Release). Loading a pack is: `AssetManifest.load()` →
`packUrls(manifest, id)` → feed URLs to TextureLoader/GLTFLoader/audio
buffers. Any failure keeps the procedural fallback, so the game never breaks
offline.
