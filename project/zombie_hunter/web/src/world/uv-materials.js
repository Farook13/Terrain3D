/* world/uv-materials.js — world-scale UV correction for built geometry.
   Box/cylinder UVs always span 0..1 per face, which stretches one photo
   texture over a 20 m wall or a 1 m well. The fix used here (and the pattern
   to keep when KTX2 packs stream in): clone the material with cloned maps
   whose repeat is derived from the surface's real-world size, so texel
   density stays roughly constant everywhere (~1 texture tile per 7 m wide,
   4 m tall for walls; 6 tiles around the well cylinder). Variants are cached
   per (material, repeat) so buildings share programs/textures. */
(function () {
  'use strict';
  const cache = new Map();
  const SLOTS = ['map', 'normalMap', 'roughnessMap', 'aoMap', 'emissiveMap'];

  function cloneTex(tex, rx, ry) {
    const c = tex.clone();
    c.wrapS = c.wrapT = THREE.RepeatWrapping;
    c.repeat.set(rx, ry);
    c.needsUpdate = true;
    return c;
  }
  function cloneScaled(mat, rx, ry) {
    const m = mat.clone();
    SLOTS.forEach(function (k) { if (mat[k]) m[k] = cloneTex(mat[k], rx, ry); });
    m.needsUpdate = true;
    return m;
  }
  function wallVariant(mat, w, h, d) {
    const rx = Math.max(1, Math.min(6, Math.round(((w + d) / 2) / 7)));
    const ry = Math.max(1, Math.min(4, Math.round(h / 4)));
    const key = mat.uuid + '|' + rx + '|' + ry;
    if (!cache.has(key)) cache.set(key, cloneScaled(mat, rx, ry));
    return cache.get(key);
  }
  window.UVMaterials = { cloneScaled: cloneScaled, wallVariant: wallVariant };
})();
