/* hud/crosshair.js — dynamic shotgun crosshair + hitmarker.
   Four ticks sit at var(--sp) from centre. Firing kicks the gap wide
   (recoil feedback), it relaxes back to rest, and moving/sprinting holds it
   open a little — matching the real pellet spread in weapons/shotgun.js.
   Deaths/headshots flash the hitmarker (orange on crit). */
(function () {
  'use strict';
  let el = null, hm = null, last = performance.now();
  let spread = 9;           // current gap, px
  const BASE = 9;           // resting gap, px
  let moveF = 0;            // 0 still .. 1 sprinting
  let hmTimer = 0;

  function apply() {
    if (el) el.style.setProperty('--sp', spread.toFixed(1) + 'px');
  }
  function frame(now) {
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000));
    last = now;
    const target = BASE + moveF * 8;
    spread += (target - spread) * (1 - Math.exp(-11 * dt));
    apply();
    requestAnimationFrame(frame);
  }
  function init() {
    el = document.getElementById('crosshair');
    hm = document.getElementById('hitmarker');
    if (!el) return;
    apply();
    requestAnimationFrame(frame);
  }

  window.CrosshairUI = {
    init: init,
    kick: function (power) {
      spread = Math.min(36, spread + (power || 10));
      apply();
      if (el) {
        el.classList.add('fire');
        setTimeout(function () { if (el) el.classList.remove('fire'); }, 70);
      }
    },
    setMoveState: function (f) {
      moveF = (typeof f === 'number') ? Math.max(0, Math.min(1, f)) : 0;
    },
    hit: function (crit) {
      if (!hm) hm = document.getElementById('hitmarker');
      if (!hm) return;
      hm.className = crit ? 'crit' : '';
      hm.style.opacity = '1';
      hm.style.transform = 'translate(-50%,-50%) rotate(45deg) scale(1.25)';
      clearTimeout(hmTimer);
      hmTimer = setTimeout(function () {
        if (hm) { hm.style.opacity = '0'; hm.style.transform = 'translate(-50%,-50%) rotate(45deg) scale(1)'; }
      }, crit ? 240 : 150);
    }
  };

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
