/* physics/fixed-step.js — clamped fixed-timestep loop + capsule-controller helpers.
   The simulation advances in exact 1/60 s steps regardless of display refresh
   rate; excess frame time is dropped (never more than maxSteps per frame) so a
   hiccup can never spiral. A Rapier3D/Cannon-es world can later plug into the
   same onStep callback without touching the frame loop. */
(function () {
  'use strict';
  class FixedLoop {
    constructor(hz, maxSteps) {
      this.h = 1 / (hz || 60);
      this.max = maxSteps || 4;
      this.acc = 0;
    }
    push(frameDt, onStep) {
      if (!(frameDt > 0)) return 0;
      this.acc = Math.min(this.acc + frameDt, this.h * this.max * 2);
      let n = 0;
      while (this.acc >= this.h && n < this.max) {
        onStep(this.h);
        this.acc -= this.h;
        n++;
      }
      if (n >= this.max) this.acc = 0; // drop backlog instead of spiralling
      return n;
    }
  }
  window.FixedLoop = FixedLoop;

  /* Capsule controller helpers (player eye height = capsule top). */
  window.Capsule = {
    approach: function (cur, target, dt, rate) {
      return cur + (target - cur) * (1 - Math.exp(-(rate || 10) * dt));
    },
    coyoteOk: function (lastGroundAt, now, windowS) {
      return (now - lastGroundAt) <= (windowS === undefined ? 0.12 : windowS);
    }
  };
})();
