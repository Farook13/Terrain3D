/* weapons/shotgun.js — pure pellet-spread math for the shotgun (and pistol).
   Triangular distribution (sum of two uniforms) keeps most pellets near the
   centre with a few wild ones — the classic shotgun cone. Spread widens with
   movement, sprinting and accumulated recoil, and the same value drives the
   dynamic crosshair so what you see is what you shoot. */
(function () {
  'use strict';
  function tri() { return Math.random() + Math.random() - 1; } // -1..1, peaked at 0
  window.ShotgunSpread = {
    offset: function (spread) {
      return [tri() * spread, tri() * spread];
    },
    effective: function (base, opts) {
      opts = opts || {};
      let s = base;
      if (opts.sprinting) s *= 1.5;
      else if (opts.moving) s *= 1.25;
      if (opts.recoil) s *= 1 + opts.recoil * 2.2;
      return s;
    },
    /* Returns `count` [rightOffset, upOffset] pairs. */
    cone: function (count, spread) {
      const out = [];
      for (let i = 0; i < count; i++) out.push([tri() * spread, tri() * spread]);
      return out;
    }
  };
})();
