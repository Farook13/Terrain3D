/* assets/manifest-loader.js — streamed external asset packs.
   Loads assets/manifest.json (pack list + sizes + CDN base), resolves file
   URLs for THREE.TextureLoader/GLTFLoader, and fails soft: every pack entry
   declares a procedural fallback that is already built into the game, so a
   missing/slow CDN file degrades to the current look instead of breaking.
   Packs are budgeted to < 1 GB total (see manifest.json). */
(function () {
  'use strict';
  window.AssetManifest = {
    load: function (url) {
      let ctl = null;
      let timer = 0;
      const opts = {};
      if (typeof AbortController !== 'undefined') {
        ctl = new AbortController();
        opts.signal = ctl.signal;
        timer = setTimeout(function () { ctl.abort(); }, 8000);
      }
      return fetch(url || 'src/assets/manifest.json', opts)
        .then(function (r) {
          if (!r.ok) throw new Error('manifest HTTP ' + r.status);
          return r.json();
        })
        .finally(function () { clearTimeout(timer); });
    },
    packById: function (manifest, id) {
      const packs = (manifest && manifest.packs) || [];
      for (let i = 0; i < packs.length; i++) if (packs[i].id === id) return packs[i];
      return null;
    },
    urlFor: function (manifest, filePath) {
      const base = (manifest && manifest.baseUrl) || '';
      return base.replace(/\/$/, '') + '/' + String(filePath).replace(/^\//, '');
    },
    /* Absolute URLs for every file in a pack, for preloading/streaming. */
    packUrls: function (manifest, packId) {
      const pack = this.packById(manifest, packId);
      if (!pack) return [];
      const self = this;
      return (pack.files || []).map(function (f) { return self.urlFor(manifest, f.path); });
    }
  };
})();
