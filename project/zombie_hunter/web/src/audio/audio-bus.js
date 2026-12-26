/* audio/audio-bus.js — Web Audio bus mixer.
   Graph: sources -> per-play gain -> sfx/foley/ambience -> master -> compressor -> destination.
   - SFX bus:      gunfire, hits, UI, explosions
   - Foley bus:    footsteps (by surface), jump/land, pump/reload handling
   - Ambience bus: night wind loop, distant town hum
   Positional cues are cheap stereo panners fed with a pan value computed from
   the listener yaw (see game.js groan wiring). Full HRTF PannerNodes can be
   swapped in behind the same pan() API later. */
(function () {
  'use strict';
  class AudioBus {
    constructor(ctx) {
      this.ctx = ctx;
      const comp = ctx.createDynamicsCompressor();
      comp.threshold.value = -18;
      comp.ratio.value = 8;
      comp.attack.value = 0.003;
      comp.release.value = 0.24;
      comp.connect(ctx.destination);
      this.compressor = comp;

      function bus(level) {
        const g = ctx.createGain();
        g.gain.value = level;
        g.connect(comp);
        return g;
      }
      this.sfx = bus(0.9);
      this.foley = bus(0.75);
      this.ambience = bus(0.5);
      this.master = bus(0.9);
      // route sub-buses through master so one fader rides everything
      [this.sfx, this.foley, this.ambience].forEach(function (b) {
        b.disconnect();
        b.connect(this.master);
      }, this);
    }
    pan(panValue, out) {
      const dest = out || this.sfx;
      if (!this.ctx.createStereoPanner) return dest;
      const p = this.ctx.createStereoPanner();
      p.pan.value = Math.max(-1, Math.min(1, panValue || 0));
      p.connect(dest);
      return p;
    }
    setMaster(level) { this.master.gain.value = Math.max(0, Math.min(1.5, level)); }
  }
  window.AudioBus = AudioBus;
})();
