#!/usr/bin/env node
/* web/tools/build.mjs — assemble the single-file htmlpreview build.
   Source of truth stays modular:
     android3d/template.html        (shell + HUD CSS/DOM)
     android3d/game.js              (core simulation/rendering)
     web/src/physics/fixed-step.js  (fixed timestep + capsule helpers)
     web/src/audio/audio-bus.js     (Master/SFX/Foley/Ambience mixer)
     web/src/weapons/shotgun.js     (pellet spread)
     web/src/hud/crosshair.js       (dynamic crosshair/hitmarker)
     web/src/world/uv-materials.js  (world-scale UV variants)
     web/src/assets/manifest-loader.js (streamed pack URLs)
   The phone link (htmlpreview) can only serve one HTML file, so this tool
   inlines those modules + Three.js + the small photo-texture set into
   project/zombie_hunter/index.html. Everything large stays external and is
   addressed through web/src/assets/manifest.json (<= ~1 GiB budget).

   Usage: node web/tools/build.mjs
   Env overrides: THREE_MIN=/path/three.min.js PHOTO_TEX=/path/photo_tex.json */
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));       // web/tools
const zh = join(here, '..', '..');                          // zombie_hunter/
const MODULES = [
  'src/physics/fixed-step.js',
  'src/audio/audio-bus.js',
  'src/weapons/shotgun.js',
  'src/hud/crosshair.js',
  'src/world/uv-materials.js',
  'src/assets/manifest-loader.js'
];

function read(p) { return readFileSync(p, 'utf8'); }
function assertSafe(label, text) {
  if (text.toLowerCase().includes('</script')) throw new Error(label + ' contains </script');
}

const tpl = read(join(zh, 'android3d', 'template.html'));
const three = read(process.env.THREE_MIN || '/tmp/three_pkg/package/build/three.min.js');
const game = read(join(zh, 'android3d', 'game.js'));
const photo = read(process.env.PHOTO_TEX || '/tmp/photo_tex.json');
const modules = MODULES.map((m) => '\n/* ===== ' + m + ' ===== */\n' + read(join(here, '..', m))).join('\n');

assertSafe('three.min.js', three);
assertSafe('photo_tex.json', photo);
assertSafe('modules', modules);
assertSafe('game.js', game);

const out = tpl
  .replace('/*__THREE_INLINE__*/', three)
  .replace('/*__PHOTO_DATA__*/{}', photo) // consume template's dev-mode {} fallback too
  .replace('/*__MODULES_INLINE__*/', modules)
  .replace('/*__GAME_JS__*/', game);

for (const ph of ['/*__THREE_INLINE__*/', '/*__PHOTO_DATA__*/', '/*__MODULES_INLINE__*/', '/*__GAME_JS__*/']) {
  if (out.includes(ph)) throw new Error('placeholder left in output: ' + ph);
}
if (!out.includes('player.pos.z - sz')) throw new Error('zombie spawn fix missing from output');
if (!out.includes('FixedLoop') || !out.includes('AudioBus') || !out.includes('CrosshairUI')) {
  throw new Error('modular pieces missing from output');
}

const dest = join(zh, 'index.html');
writeFileSync(dest, out);
console.log('wrote ' + dest + ' (' + Buffer.byteLength(out) + ' bytes)');
