(() => {
'use strict';
/* ============================================================
   RAVENWOOD — Zombie Hunter 3D (Android-first, Three.js)
   Single-file build: template.html + three.min.js + this file.
   ============================================================ */
const $ = id => document.getElementById(id);
const clamp = (v, a, b) => v < a ? a : (v > b ? b : v);
const lerp = (a, b, f) => a + (b - a) * f;
const rand = (a, b) => a + Math.random() * (b - a);
const randi = (a, b) => Math.floor(rand(a, b + 1));
const TAU = Math.PI * 2;
let _seed = 20261226;
function srand() { _seed = (_seed * 1664525 + 1013904223) >>> 0; return _seed / 4294967296; }
function srange(a, b) { return a + srand() * (b - a); }
function angDiff(a, b) { let d = (a - b) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; }
function turnToward(cur, target, maxStep) { return cur + clamp(angDiff(target, cur), -maxStep, maxStep); }
const V3 = (x, y, z) => new THREE.Vector3(x || 0, y || 0, z || 0);

const isTouch = ('ontouchstart' in window) || (navigator.maxTouchPoints || 0) > 0;
const WORLD_W = 240, WORLD_D = 180; // metres

/* ================= renderer / scene ================= */
const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.outputEncoding = THREE.sRGBEncoding;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.22;
$('scene').appendChild(renderer.domElement);
const MAX_ANISO = Math.min(8, renderer.capabilities.getMaxAnisotropy());

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x070b16);
scene.fog = new THREE.FogExp2(0x0a101d, 0.0088);

const camera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.05, 900);
camera.rotation.order = 'YXZ';
scene.add(camera);

/* lights */
scene.add(new THREE.HemisphereLight(0x3a4a6e, 0x201c14, 0.52));
const moonLight = new THREE.DirectionalLight(0x9db4e4, 1.05);
moonLight.castShadow = true;
moonLight.shadow.mapSize.set(isTouch ? 1024 : 2048, isTouch ? 1024 : 2048);
moonLight.shadow.camera.left = -46; moonLight.shadow.camera.right = 46;
moonLight.shadow.camera.top = 46; moonLight.shadow.camera.bottom = -46;
moonLight.shadow.camera.near = 1; moonLight.shadow.camera.far = 320;
moonLight.shadow.bias = -0.0006;
scene.add(moonLight); scene.add(moonLight.target);

const flashlight = new THREE.SpotLight(0xffe2b0, 3.4, 75, 0.46, 0.55, 1.1);
flashlight.position.set(0.15, -0.08, 0.05);
const flashTarget = new THREE.Object3D();
flashTarget.position.set(0, -0.02, -12);
camera.add(flashTarget);
flashlight.target = flashTarget;
camera.add(flashlight);

const transientLight = new THREE.PointLight(0xff8a3c, 0, 34, 1.8);
scene.add(transientLight);

/* ================= procedural textures ================= */
function canvasTex(w, h, draw, rx, ry) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  if (rx) t.repeat.set(rx, ry || rx);
  t.encoding = THREE.sRGBEncoding;
  t.anisotropy = MAX_ANISO;
  return t;
}
function speckle(g, w, h, n, colors, smin, smax, alpha) {
  for (let i = 0; i < n; i++) {
    g.globalAlpha = (alpha || 0.5) * (0.4 + Math.random() * 0.6);
    g.fillStyle = colors[randi(0, colors.length - 1)];
    const s = rand(smin, smax);
    g.beginPath(); g.ellipse(Math.random() * w, Math.random() * h, s, s * rand(0.4, 1), rand(0, 3), 0, TAU); g.fill();
  }
  g.globalAlpha = 1;
}
function cracks(g, w, h, n, color) {
  g.strokeStyle = color; g.lineWidth = 1.4;
  for (let i = 0; i < n; i++) {
    let x = Math.random() * w, y = Math.random() * h;
    g.beginPath(); g.moveTo(x, y);
    for (let s = 0; s < 5; s++) { x += rand(-34, 44); y += rand(-20, 24); g.lineTo(x, y); }
    g.stroke();
  }
}
const TEX = {};
function blob(g, w, h, x, y, rx, ry, rot) {
  const xs = [x], ys = [y];
  if (x < rx) { xs.push(x + w, x - w); }
  if (x > w - rx) { xs.push(x - w, x + w); }
  if (y < ry) { ys.push(y + h, y - h); }
  if (y > h - ry) { ys.push(y - h, y + h); }
  for (const xx of xs) for (const yy of ys) {
    g.beginPath(); g.ellipse(xx, yy, rx, ry, rot, 0, TAU); g.fill();
  }
}
function blotches(g, w, h, n, cols, rmin, rmax, alpha) {
  for (let i = 0; i < n; i++) {
    g.globalAlpha = alpha * rand(0.45, 1.15);
    g.fillStyle = cols[randi(0, cols.length - 1)];
    const r = rand(rmin, rmax);
    blob(g, w, h, Math.random() * w, Math.random() * h, r, r * rand(0.4, 1), rand(0, TAU));
  }
  g.globalAlpha = 1;
}
function grain(g, w, h, n, cols, smin, smax, alpha) {
  for (let i = 0; i < n; i++) {
    g.globalAlpha = alpha * rand(0.4, 1.1);
    g.fillStyle = cols[randi(0, cols.length - 1)];
    const sz = rand(smin, smax);
    blob(g, w, h, Math.random() * w, Math.random() * h, sz, sz * rand(0.5, 1), rand(0, TAU));
  }
  g.globalAlpha = 1;
}
function crackLines(g, w, h, n, color, lw, maxLen) {
  g.strokeStyle = color; g.lineWidth = lw; g.lineCap = 'round';
  for (let i = 0; i < n; i++) {
    let x = Math.random() * w, y = Math.random() * h;
    const steps = randi(3, 7);
    g.beginPath(); g.moveTo(x, y);
    for (let k = 0; k < steps; k++) {
      x += rand(-maxLen, maxLen); y += rand(-maxLen * 0.6, maxLen * 0.6);
      g.lineTo(x, y);
    }
    g.stroke();
    if (Math.random() < 0.5) { // branch
      g.beginPath(); g.moveTo(x, y);
      g.lineTo(x + rand(-maxLen, maxLen), y + rand(-maxLen, maxLen));
      g.stroke();
    }
  }
}
function scratchLines(g, w, h, n, color, lw, len) {
  g.strokeStyle = color; g.lineWidth = lw; g.lineCap = 'round';
  for (let i = 0; i < n; i++) {
    const x = Math.random() * w, y = Math.random() * h, a = rand(0, TAU), l = rand(len * 0.3, len);
    g.globalAlpha = rand(0.25, 0.8);
    g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l); g.stroke();
  }
  g.globalAlpha = 1;
}
function normalFromTex(tex, strength) {
  const src = tex.image, w = src.width, h = src.height;
  const sd = src.getContext('2d').getImageData(0, 0, w, h).data;
  const lum = new Float32Array(w * h);
  for (let i = 0; i < w * h; i++) {
    lum[i] = (sd[i * 4] * 0.299 + sd[i * 4 + 1] * 0.587 + sd[i * 4 + 2] * 0.114) / 255;
  }
  const out = document.createElement('canvas'); out.width = w; out.height = h;
  const og = out.getContext('2d');
  const od = og.createImageData(w, h);
  const at = (x, y) => lum[(((y + h) % h) * w) + ((x + w) % w)];
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const gx = ((at(x + 1, y - 1) + 2 * at(x + 1, y) + at(x + 1, y + 1))
                - (at(x - 1, y - 1) + 2 * at(x - 1, y) + at(x - 1, y + 1))) * strength;
      const gy = ((at(x - 1, y + 1) + 2 * at(x, y + 1) + at(x + 1, y + 1))
                - (at(x - 1, y - 1) + 2 * at(x, y - 1) + at(x + 1, y - 1))) * strength;
      const inv = 1 / Math.sqrt(gx * gx + gy * gy + 1);
      const o = (y * w + x) * 4;
      od[o] = (-gx * inv * 0.5 + 0.5) * 255;
      od[o + 1] = (-gy * inv * 0.5 + 0.5) * 255;
      od[o + 2] = (inv * 0.5 + 0.5) * 255;
      od[o + 3] = 255;
    }
  }
  og.putImageData(od, 0, 0);
  const t = new THREE.CanvasTexture(out);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.repeat.copy(tex.repeat); t.offset.copy(tex.offset);
  t.anisotropy = MAX_ANISO;
  return t;
}
function roughFromTex(tex, base) {
  const src = tex.image, w = src.width, h = src.height;
  const sd = src.getContext('2d').getImageData(0, 0, w, h).data;
  const out = document.createElement('canvas'); out.width = w; out.height = h;
  const og = out.getContext('2d');
  const od = og.createImageData(w, h);
  for (let i = 0; i < w * h; i++) {
    const lum = (sd[i * 4] * 0.299 + sd[i * 4 + 1] * 0.587 + sd[i * 4 + 2] * 0.114) / 255;
    const v = clamp(base + (1 - lum) * 120, 0, 255);
    od[i * 4] = od[i * 4 + 1] = od[i * 4 + 2] = v;
    od[i * 4 + 3] = 255;
  }
  og.putImageData(od, 0, 0);
  const t = new THREE.CanvasTexture(out);
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.repeat.copy(tex.repeat); t.offset.copy(tex.offset);
  t.anisotropy = MAX_ANISO;
  return t;
}

TEX.dirt = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#37331f'; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 260, ['#413b22', '#2e2b18', '#4a4430', '#3a3524'], 18, 90, 0.30);
  blotches(g, w, h, 150, ['#33291b', '#453a26'], 8, 40, 0.35);          // dark soil
  blotches(g, w, h, 90, ['#585438', '#4c4f2e'], 3, 14, 0.5);           // dry moss
  grain(g, w, h, 5200, ['#5b563e', '#211d12', '#6b654c', '#2a2617'], 0.8, 2.6, 0.8);
  grain(g, w, h, 700, ['#7a7663', '#8b8672', '#5d594b'], 1.2, 3.2, 0.85); // pebbles
  g.lineCap = 'round';
  for (let i = 0; i < 900; i++) { // dead grass strokes
    const x = Math.random() * w, y = Math.random() * h;
    g.strokeStyle = Math.random() < 0.6 ? 'rgba(122,112,70,0.55)' : 'rgba(66,70,40,0.6)';
    g.lineWidth = rand(0.8, 1.6);
    g.beginPath(); g.moveTo(x, y);
    g.lineTo(x + rand(-3, 3), y - rand(3, 8));
    g.stroke();
  }
  crackLines(g, w, h, 10, 'rgba(24,20,12,0.5)', 1.3, 26);
}, 30, 22);

TEX.asphalt = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#24262a'; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 200, ['#2a2d33', '#1e2126', '#31353d'], 20, 110, 0.28);
  // repair patches
  for (let i = 0; i < 10; i++) {
    g.globalAlpha = rand(0.18, 0.4);
    g.fillStyle = Math.random() < 0.5 ? '#191c20' : '#2e3238';
    const x = Math.random() * w, y = Math.random() * h, pw = rand(50, 150), ph2 = rand(30, 90);
    for (const ox of [0, -w, w]) for (const oy of [0, -h, h]) g.fillRect(x + ox, y + oy, pw, ph2);
  }
  g.globalAlpha = 1;
  grain(g, w, h, 9000, ['#3c424b', '#14171b', '#4b525d', '#20242a'], 0.7, 1.8, 0.85); // aggregate
  blotches(g, w, h, 40, ['#101215'], 12, 44, 0.5);                                    // oil stains
  crackLines(g, w, h, 16, 'rgba(10,11,13,0.75)', 1.6, 40);
  crackLines(g, w, h, 10, 'rgba(150,155,165,0.20)', 1, 36);                            // crack highlights
  g.strokeStyle = 'rgba(12,13,15,0.8)'; g.lineWidth = rand(5, 8); g.lineCap = 'round'; // tar snakes
  for (let i = 0; i < 5; i++) {
    let x = Math.random() * w, y = Math.random() * h;
    g.beginPath(); g.moveTo(x, y);
    for (let k = 0; k < 4; k++) { x += rand(-70, 90); y += rand(-30, 30); g.lineTo(x, y); }
    g.stroke();
  }
});

TEX.brick = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#756c5e'; g.fillRect(0, 0, w, h); // mortar
  grain(g, w, h, 1500, ['#655d4f', '#877f6f'], 1, 3, 0.5);
  const bh = 24, bw = 72;
  const palette = ['#8a4a38', '#7d4030', '#96523e', '#6f3a2c', '#84503c', '#75463a', '#5d332a'];
  for (let y = 0, row = 0; y < h; y += bh, row++) {
    const off = (row % 2) * bw / 2;
    for (let x = -bw; x < w + bw; x += bw) {
      const bx = x + off;
      g.fillStyle = palette[randi(0, palette.length - 1)];
      if (Math.random() < 0.06) g.fillStyle = '#3d2c26'; // burnt brick
      g.fillRect(bx + 2.5, y + 2.5, bw - 5, bh - 5);
      const gr = g.createLinearGradient(0, y, 0, y + bh);
      gr.addColorStop(0, 'rgba(255,235,210,0.16)');
      gr.addColorStop(0.5, 'rgba(0,0,0,0)');
      gr.addColorStop(1, 'rgba(0,0,0,0.28)');
      g.fillStyle = gr;
      g.fillRect(bx + 2.5, y + 2.5, bw - 5, bh - 5);
      if (Math.random() < 0.35) { // chips / pitting
        g.fillStyle = 'rgba(30,20,16,0.5)';
        g.fillRect(bx + rand(6, bw - 16), y + rand(4, bh - 10), rand(3, 9), rand(2, 5));
      }
      if (Math.random() < 0.12) { // efflorescence
        g.fillStyle = 'rgba(220,214,196,0.20)';
        g.fillRect(bx + rand(4, 30), y + rand(3, 12), rand(10, 30), rand(4, 9));
      }
    }
  }
  for (let i = 0; i < 30; i++) { // grime streaks
    g.fillStyle = 'rgba(34,30,24,' + rand(0.08, 0.3) + ')';
    g.fillRect(Math.random() * w, Math.random() * h * 0.5, rand(2, 8), rand(60, 260));
  }
  blotches(g, w, h, 40, ['#241f18'], 10, 46, 0.3);
  const gr2 = g.createLinearGradient(0, h * 0.55, 0, h);
  gr2.addColorStop(0, 'rgba(22,20,15,0)'); gr2.addColorStop(1, 'rgba(22,20,15,0.5)');
  g.fillStyle = gr2; g.fillRect(0, 0, w, h);
}, 3, 2);

TEX.concrete = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#7b786f'; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 320, ['#6b6861', '#88857d', '#5d5b55', '#918e85'], 14, 80, 0.30);
  grain(g, w, h, 6000, ['#8f8c83', '#5f5c55', '#9c9991'], 0.7, 2, 0.65);
  g.fillStyle = 'rgba(40,39,35,0.35)';
  for (let y = 64; y < h; y += 128) g.fillRect(0, y, w, 2.5);            // formwork seams
  for (let x = 64; x < w; x += 128) {
    for (let y = 32; y < h; y += 128) {                                   // tie holes
      g.beginPath(); g.arc(x, y, 5, 0, TAU); g.fill();
    }
  }
  for (let i = 0; i < 34; i++) { // rain streaks
    g.fillStyle = 'rgba(36,35,31,' + rand(0.1, 0.3) + ')';
    g.fillRect(Math.random() * w, Math.random() * h * 0.4, rand(2, 7), rand(70, 280));
  }
  blotches(g, w, h, 46, ['#45423c'], 6, 30, 0.4);                        // spalling
  blotches(g, w, h, 60, ['#55603c'], 4, 20, 0.20);                       // algae
  crackLines(g, w, h, 12, 'rgba(32,31,28,0.6)', 1.3, 42);
}, 2, 2);

TEX.stone = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#4e4c45'; g.fillRect(0, 0, w, h);
  const rows = 5;
  for (let r = 0; r < rows; r++) {
    let x = -rand(0, 50);
    const y = r * h / rows, rh = h / rows;
    while (x < w) {
      const bw2 = rand(80, 170), v = rand(0.78, 1.18);
      const base = 'rgb(' + (122 * v | 0) + ',' + (118 * v | 0) + ',' + (106 * v | 0) + ')';
      g.fillStyle = base;
      g.fillRect(x + 4, y + 4, bw2 - 8, rh - 8);
      g.fillStyle = 'rgba(255,255,255,0.13)';
      g.fillRect(x + 4, y + 4, bw2 - 8, 5);
      g.fillRect(x + 4, y + 4, 5, rh - 8);
      g.fillStyle = 'rgba(0,0,0,0.28)';
      g.fillRect(x + 4, y + rh - 10, bw2 - 8, 6);
      g.fillRect(x + bw2 - 10, y + 4, 6, rh - 8);
      grain(g, 0, 0, 0, [], 0, 0, 0); // no-op keep order stable
      for (let i = 0; i < 26; i++) {
        g.fillStyle = Math.random() < 0.5 ? 'rgba(0,0,0,0.16)' : 'rgba(255,255,255,0.10)';
        g.fillRect(x + rand(8, bw2 - 12), y + rand(8, rh - 12), rand(1.5, 4), rand(1.5, 4));
      }
      x += bw2;
    }
  }
  blotches(g, w, h, 80, ['#4d5c35'], 4, 18, 0.28);   // moss in joints
  blotches(g, w, h, 36, ['#2e2c28'], 8, 40, 0.3);
  crackLines(g, w, h, 8, 'rgba(24,23,20,0.55)', 1.4, 36);
}, 2, 1.2);

TEX.wood = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#684b2f'; g.fillRect(0, 0, w, h);
  const ph = 64;
  for (let y = 0; y < h; y += ph) {
    const v = rand(0.78, 1.14);
    const gr = g.createLinearGradient(0, y, 0, y + ph);
    gr.addColorStop(0, 'rgb(' + (124 * v | 0) + ',' + (92 * v | 0) + ',' + (58 * v | 0) + ')');
    gr.addColorStop(1, 'rgb(' + (96 * v | 0) + ',' + (68 * v | 0) + ',' + (42 * v | 0) + ')');
    g.fillStyle = gr;
    g.fillRect(0, y + 2, w, ph - 4);
    for (let i = 0; i < 16; i++) { // grain
      const gy = y + rand(5, ph - 5);
      g.strokeStyle = Math.random() < 0.6 ? 'rgba(52,34,16,0.35)' : 'rgba(190,150,100,0.25)';
      g.lineWidth = rand(0.8, 1.8);
      g.beginPath(); g.moveTo(-6, gy);
      g.bezierCurveTo(w * 0.3, gy + rand(-4, 4), w * 0.7, gy + rand(-4, 4), w + 6, gy + rand(-3, 3));
      g.stroke();
    }
    if (Math.random() < 0.75) { // knot
      const kx = rand(30, w - 30), ky = y + rand(16, ph - 16);
      for (let rr2 = 9; rr2 > 1; rr2 -= 2) {
        g.strokeStyle = 'rgba(44,28,12,0.55)'; g.lineWidth = 1.4;
        g.beginPath(); g.ellipse(kx, ky, rr2 * 1.7, rr2, 0, 0, TAU); g.stroke();
      }
      g.fillStyle = '#2e1d0e';
      g.beginPath(); g.ellipse(kx, ky, 3.4, 2, 0, 0, TAU); g.fill();
    }
    g.fillStyle = 'rgba(20,12,5,0.9)';
    g.fillRect(0, y, w, 3.5);
    const seamX = rand(0, w);
    g.fillRect(seamX, y, 3.5, ph);
    g.fillStyle = 'rgba(30,30,30,0.8)';
    [10, w - 10, seamX + 12, seamX - 12].forEach(nx => {
      if (nx > 3 && nx < w - 3) { g.beginPath(); g.arc(nx, y + ph / 2, 2.4, 0, TAU); g.fill(); }
    });
    if (Math.random() < 0.5) { // weathered grey patch
      g.fillStyle = 'rgba(140,138,128,0.20)';
      blob(g, w, h, Math.random() * w, y + ph / 2, rand(40, 120), rand(10, 22), 0);
    }
  }
  blotches(g, w, h, 30, ['#2a1c0e'], 6, 26, 0.28);
}, 2, 1);

TEX.roof = canvasTex(512, 256, (g, w, h) => {
  g.fillStyle = '#28282c'; g.fillRect(0, 0, w, h);
  const rh = 36, sw = 58;
  for (let y = 0, row = 0; y < h; y += rh, row++) {
    const off = (row % 2) * sw / 2;
    for (let x = -sw; x < w + sw; x += sw) {
      const v = rand(0.75, 1.18);
      const gr = g.createLinearGradient(0, y, 0, y + rh);
      gr.addColorStop(0, 'rgb(' + (66 * v | 0) + ',' + (65 * v | 0) + ',' + (70 * v | 0) + ')');
      gr.addColorStop(1, 'rgb(' + (38 * v | 0) + ',' + (38 * v | 0) + ',' + (42 * v | 0) + ')');
      g.fillStyle = gr;
      g.fillRect(x + off + 2, y, sw - 4, rh - 3);
    }
    g.fillStyle = 'rgba(0,0,0,0.6)';
    g.fillRect(0, y + rh - 6, w, 6);
  }
  blotches(g, w, h, 60, ['#47552f'], 4, 20, 0.3);      // moss
  blotches(g, w, h, 50, ['#6e4a2a'], 3, 14, 0.35);     // rust bleed
  grain(g, w, h, 1400, ['#101013', '#55565c'], 0.8, 2.4, 0.6);
}, 4, 2);

TEX.rust = canvasTex(512, 512, (g, w, h) => {
  const bg = g.createLinearGradient(0, 0, w, h);
  bg.addColorStop(0, '#77685c'); bg.addColorStop(1, '#66584c');
  g.fillStyle = bg; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 320, ['#8a4a26', '#74401f', '#9c5a2e', '#5d4630'], 4, 42, 0.5);
  blotches(g, w, h, 160, ['#a86a3a', '#b5773f'], 2, 14, 0.55);
  grain(g, w, h, 5200, ['#c08550', '#3a2c1e', '#8f5a30'], 0.8, 2.6, 0.7);
  blotches(g, w, h, 260, ['#2e2118'], 1, 5, 0.65);      // pitting
  scratchLines(g, w, h, 34, 'rgba(210,205,195,0.7)', 1.3, 90); // bare metal scratches
  for (let i = 0; i < 22; i++) { // drip streaks
    g.fillStyle = 'rgba(110,62,28,' + rand(0.15, 0.4) + ')';
    g.fillRect(Math.random() * w, Math.random() * h * 0.5, rand(2, 6), rand(60, 220));
  }
}, 2, 2);

TEX.carPaint = canvasTex(512, 512, (g, w, h) => {
  const bg = g.createLinearGradient(0, 0, w, h);
  bg.addColorStop(0, '#d2d3d5'); bg.addColorStop(0.5, '#c2c3c6'); bg.addColorStop(1, '#b4b5b8');
  g.fillStyle = bg; g.fillRect(0, 0, w, h);
  grain(g, w, h, 2600, ['#e8e9eb', '#9fa1a6'], 0.6, 1.4, 0.5); // metallic flake
  blotches(g, w, h, 120, ['#b9babd', '#a9aaad'], 14, 70, 0.22); // panel shading / dust
  blotches(g, w, h, 200, ['#8a4a26', '#74401f'], 2, 18, 0.5);   // rust blooms
  blotches(g, w, h, 90, ['#a86a3a'], 1, 7, 0.6);
  grain(g, w, h, 1600, ['#5d3a22', '#9c6032'], 0.7, 2.2, 0.6);
  scratchLines(g, w, h, 40, 'rgba(238,238,240,0.75)', 1.2, 110);
  scratchLines(g, w, h, 26, 'rgba(52,44,38,0.6)', 1.4, 80);
  for (let i = 0; i < 14; i++) { // stone chips
    g.fillStyle = 'rgba(70,58,44,0.85)';
    g.beginPath(); g.ellipse(Math.random() * w, Math.random() * h, rand(1.5, 4), rand(1, 3), rand(0, 3), 0, TAU); g.fill();
  }
  const gr = g.createLinearGradient(0, h * 0.45, 0, h); // road dust low on panels
  gr.addColorStop(0, 'rgba(52,42,30,0)');
  gr.addColorStop(1, 'rgba(52,42,30,0.42)');
  g.fillStyle = gr; g.fillRect(0, 0, w, h);
});

TEX.sandbag = canvasTex(512, 256, (g, w, h) => {
  g.fillStyle = '#554a38'; g.fillRect(0, 0, w, h);
  const rh = 42, bw = 92;
  for (let y = 0, row = 0; y < h; y += rh, row++) {
    const off = (row % 2) * bw / 2;
    for (let x = -bw; x < w + bw; x += bw) {
      const cx = x + off + bw / 2, cy = y + rh / 2;
      const v = rand(0.82, 1.16);
      const gr = g.createRadialGradient(cx, cy - 6, 4, cx, cy, bw / 2);
      gr.addColorStop(0, 'rgb(' + (146 * v | 0) + ',' + (132 * v | 0) + ',' + (94 * v | 0) + ')');
      gr.addColorStop(1, 'rgb(' + (96 * v | 0) + ',' + (84 * v | 0) + ',' + (58 * v | 0) + ')');
      g.fillStyle = gr;
      for (const ox of [0, -w, w]) {
        g.beginPath(); g.ellipse(cx + ox, cy, bw / 2 - 4, rh / 2 - 3, 0, 0, TAU); g.fill();
      }
      g.strokeStyle = 'rgba(60,50,34,0.55)'; g.lineWidth = 1.6; // stitching
      g.setLineDash([5, 4]);
      g.beginPath(); g.ellipse(cx, cy, bw / 2 - 10, rh / 2 - 8, 0, 0, TAU); g.stroke();
      g.setLineDash([]);
    }
  }
  grain(g, w, h, 2600, ['#6b5f45', '#3f3726'], 0.7, 2, 0.55);
  blotches(g, w, h, 40, ['#4a3f2a'], 8, 30, 0.3);
}, 10, 1.6);

TEX.cloth = canvasTex(256, 256, (g, w, h) => {
  g.fillStyle = '#8a8a86'; g.fillRect(0, 0, w, h);
  for (let y = 0; y < h; y += 3) {
    g.fillStyle = (y / 3) % 2 ? 'rgba(0,0,0,0.09)' : 'rgba(255,255,255,0.07)';
    g.fillRect(0, y, w, 1.5);
  }
  for (let x = 0; x < w; x += 3) {
    g.fillStyle = (x / 3) % 2 ? 'rgba(0,0,0,0.07)' : 'rgba(255,255,255,0.05)';
    g.fillRect(x, 0, 1.5, h);
  }
  blotches(g, w, h, 60, ['#6d6a60', '#57544c'], 6, 30, 0.35);
}, 2, 2);


TEX.skin = canvasTex(256, 256, (g, w, h) => {
  g.fillStyle = '#c9bda6'; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 220, ['#b7a888', '#a8a37e', '#c4b294', '#9c967f'], 6, 42, 0.4);
  blotches(g, w, h, 70, ['#8f9a78'], 3, 16, 0.35);
  crackLines(g, w, h, 26, 'rgba(122,44,40,0.45)', 1.1, 22);
  for (let i = 0; i < 22; i++) {
    g.fillStyle = 'rgba(110,18,16,' + rand(0.5, 0.9) + ')';
    g.beginPath(); g.ellipse(Math.random() * w, Math.random() * h, rand(2, 7), rand(1, 3), rand(0, TAU), 0, TAU); g.fill();
  }
  blotches(g, w, h, 40, ['#7d1a16'], 2, 9, 0.5);
  grain(g, w, h, 2600, ['#b3a284', '#8f8672'], 0.7, 1.8, 0.6);
});
TEX.bark = canvasTex(256, 256, (g, w, h) => {
  g.fillStyle = '#4c3d2c'; g.fillRect(0, 0, w, h);
  for (let x = 0; x < w; x += rand(10, 22)) {
    const v = rand(0.7, 1.25);
    const gr = g.createLinearGradient(x, 0, x + 16, 0);
    gr.addColorStop(0, 'rgba(20,14,8,0.55)');
    gr.addColorStop(0.5, 'rgb(' + (104 * v | 0) + ',' + (86 * v | 0) + ',' + (62 * v | 0) + ')');
    gr.addColorStop(1, 'rgba(16,11,6,0.6)');
    g.fillStyle = gr;
    g.fillRect(x, 0, 16, h);
  }
  for (let i = 0; i < 90; i++) {
    const x = Math.random() * w;
    g.strokeStyle = 'rgba(14,10,5,' + rand(0.5, 0.9) + ')';
    g.lineWidth = rand(1.2, 3);
    g.beginPath(); g.moveTo(x, -4);
    g.bezierCurveTo(x + rand(-6, 6), h * 0.33, x + rand(-6, 6), h * 0.66, x + rand(-4, 4), h + 4);
    g.stroke();
  }
  blotches(g, w, h, 90, ['#556038'], 3, 16, 0.35);
  blotches(g, w, h, 50, ['#2c2114'], 2, 10, 0.5);
}, 3, 1);
function drawWindowFrame(g, w, h) {
  g.fillStyle = '#241a10'; g.fillRect(0, 0, w, h);
  g.fillStyle = '#3a2c1c'; g.fillRect(5, 5, w - 10, h - 10);
}
TEX.windowLit = canvasTex(128, 176, (g, w, h) => {
  drawWindowFrame(g, w, h);
  const gr = g.createRadialGradient(w / 2, h * 0.42, 6, w / 2, h / 2, 110);
  gr.addColorStop(0, '#ffe9b0'); gr.addColorStop(0.45, '#f7b95e'); gr.addColorStop(1, '#8a4d16');
  g.fillStyle = gr; g.fillRect(11, 11, w - 22, h - 22);
  g.fillStyle = 'rgba(60,32,10,0.85)';
  g.beginPath(); g.moveTo(11, h - 11);
  g.quadraticCurveTo(w * 0.35, h * 0.62, w * 0.55, h - 11);
  g.quadraticCurveTo(w * 0.8, h * 0.72, w - 11, h - 11);
  g.closePath(); g.fill();
  g.fillStyle = '#241a10';
  g.fillRect(w / 2 - 4, 11, 8, h - 22);
  g.fillRect(11, h * 0.42, w - 22, 7);
  for (let i = 0; i < 8; i++) {
    g.fillStyle = 'rgba(40,26,10,' + rand(0.15, 0.4) + ')';
    g.fillRect(rand(12, w - 14), 11, rand(1.5, 3.5), rand(30, 120));
  }
});
TEX.windowDark = canvasTex(128, 176, (g, w, h) => {
  drawWindowFrame(g, w, h);
  const gr = g.createLinearGradient(0, 0, w, h);
  gr.addColorStop(0, '#3d4c5e'); gr.addColorStop(0.45, '#141c26'); gr.addColorStop(1, '#090d13');
  g.fillStyle = gr; g.fillRect(11, 11, w - 22, h - 22);
  g.fillStyle = 'rgba(200,220,245,0.16)';
  g.beginPath();
  g.moveTo(14, h - 30); g.lineTo(58, 14); g.lineTo(84, 14); g.lineTo(40, h - 30);
  g.closePath(); g.fill();
  g.fillStyle = '#241a10';
  g.fillRect(w / 2 - 4, 11, 8, h - 22);
  g.fillRect(11, h * 0.42, w - 22, 7);
  const dg = g.createLinearGradient(0, h * 0.7, 0, h);
  dg.addColorStop(0, 'rgba(90,84,66,0)'); dg.addColorStop(1, 'rgba(90,84,66,0.5)');
  g.fillStyle = dg; g.fillRect(11, h * 0.7, w - 22, h * 0.3);
});
TEX.rose = canvasTex(256, 256, (g, w, h) => {
  g.clearRect(0, 0, w, h);
  const cx = w / 2, cy = h / 2;
  const cols = ['#d98a2c', '#a83226', '#e8b64c', '#8a2a1e', '#c96a24'];
  for (let i = 0; i < 12; i++) {
    const a0 = i / 12 * TAU, a1 = (i + 1) / 12 * TAU;
    g.fillStyle = cols[i % cols.length];
    g.beginPath(); g.moveTo(cx, cy);
    g.arc(cx, cy, 116, a0, a1);
    g.closePath(); g.fill();
  }
  g.fillStyle = '#e8c46a';
  g.beginPath(); g.arc(cx, cy, 34, 0, TAU); g.fill();
  g.strokeStyle = '#1c1408'; g.lineWidth = 7;
  [116, 82, 34].forEach(r => { g.beginPath(); g.arc(cx, cy, r, 0, TAU); g.stroke(); });
  for (let i = 0; i < 12; i++) {
    const a = i / 12 * TAU;
    g.beginPath(); g.moveTo(cx + Math.cos(a) * 34, cy + Math.sin(a) * 34);
    g.lineTo(cx + Math.cos(a) * 116, cy + Math.sin(a) * 116);
    g.stroke();
  }
  const gr = g.createRadialGradient(cx - 30, cy - 34, 6, cx, cy, 150);
  gr.addColorStop(0, 'rgba(255,240,200,0.35)'); gr.addColorStop(1, 'rgba(255,240,200,0)');
  g.fillStyle = gr; g.fillRect(0, 0, w, h);
});

function radialTex(inner, outer, size) {
  return canvasTex(size || 128, size || 128, (g, w, h) => {
    const gr = g.createRadialGradient(w / 2, h / 2, 1, w / 2, h / 2, w / 2);
    gr.addColorStop(0, inner); gr.addColorStop(1, outer);
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
  });
}
TEX.glow = radialTex('rgba(255,255,255,1)', 'rgba(255,255,255,0)');
TEX.flame = canvasTex(128, 128, (g, w, h) => {
  g.clearRect(0, 0, w, h);
  const gr = g.createRadialGradient(64, 84, 4, 64, 74, 62);
  gr.addColorStop(0, 'rgba(255,240,190,0.95)');
  gr.addColorStop(0.35, 'rgba(255,170,60,0.85)');
  gr.addColorStop(0.7, 'rgba(230,80,25,0.45)');
  gr.addColorStop(1, 'rgba(180,40,10,0)');
  g.fillStyle = gr;
  g.beginPath();
  g.moveTo(64, 4);
  g.bezierCurveTo(98, 52, 104, 84, 88, 106);
  g.bezierCurveTo(76, 122, 52, 122, 40, 106);
  g.bezierCurveTo(24, 84, 30, 52, 64, 4);
  g.fill();
});
TEX.blood = canvasTex(256, 256, (g, w, h) => {
  g.clearRect(0, 0, w, h);
  g.fillStyle = 'rgba(96,10,12,0.85)';
  g.beginPath(); g.ellipse(128, 128, 86, 62, 0.4, 0, TAU); g.fill();
  for (let i = 0; i < 26; i++) {
    const a = rand(0, TAU), d = rand(40, 118);
    g.beginPath();
    g.ellipse(128 + Math.cos(a) * d, 128 + Math.sin(a) * d * 0.8, rand(4, 20), rand(3, 12), a, 0, TAU);
    g.fill();
  }
  g.fillStyle = 'rgba(70,6,10,0.9)';
  g.beginPath(); g.ellipse(118, 120, 52, 38, 0.4, 0, TAU); g.fill();
});
TEX.scorch = radialTex('rgba(8,7,6,0.95)', 'rgba(8,7,6,0)');
// alpha grass blades for instanced tufts
TEX.grassBlades = canvasTex(256, 256, (g, w, h) => {
  g.clearRect(0, 0, w, h);
  const cols = ['#39401e', '#4c5228', '#5f6132', '#2c3319', '#6e6a3e', '#7d7444'];
  g.lineCap = 'round';
  for (let i = 0; i < 120; i++) {
    const x = rand(4, w - 4), bh = rand(90, 250), bend = rand(-44, 44);
    g.strokeStyle = cols[randi(0, cols.length - 1)];
    g.lineWidth = rand(2.4, 5.2);
    g.beginPath(); g.moveTo(x, h);
    g.quadraticCurveTo(x + bend * 0.3, h - bh * 0.62, x + bend, h - bh);
    g.stroke();
    if (Math.random() < 0.3) {
      g.fillStyle = 'rgba(150,138,88,0.9)';
      g.beginPath(); g.ellipse(x + bend, h - bh, rand(2.2, 3.6), rand(4.5, 7), bend * 0.01, 0, TAU); g.fill();
    }
  }
  for (let i = 0; i < 260; i++) {
    const x = Math.random() * w, bh = rand(26, 90);
    g.strokeStyle = cols[randi(0, cols.length - 1)];
    g.lineWidth = rand(1.2, 2.4);
    g.beginPath(); g.moveTo(x, h);
    g.quadraticCurveTo(x + rand(-6, 6), h - bh * 0.6, x + rand(-12, 12), h - bh);
    g.stroke();
  }
});
TEX.grassBlades.wrapS = TEX.grassBlades.wrapT = THREE.ClampToEdgeWrapping;

TEX.tire = canvasTex(256, 256, (g, w, h) => {
  g.fillStyle = '#131314'; g.fillRect(0, 0, w, h);
  g.fillStyle = '#222224';
  const n = 9, s2 = w / n;
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const ox = (y % 2) * s2 * 0.5;
    g.save();
    g.translate(x * s2 + ox - s2 * 0.25, y * s2 + s2 * 0.5);
    g.rotate((y % 2 ? -1 : 1) * 0.5);
    g.fillRect(-s2 * 0.32, -s2 * 0.22, s2 * 0.64, s2 * 0.44);
    g.restore();
  }
  grain(g, w, h, 900, ['#0a0a0b', '#2e2e30'], 0.7, 1.8, 0.7);
}, 6, 1);

TEX.moss = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = '#33401f'; g.fillRect(0, 0, w, h);
  blotches(g, w, h, 300, ['#41542a', '#55663a', '#2c3a1e', '#66783f'], 6, 46, 0.5);
  blotches(g, w, h, 160, ['#77854c', '#202c14'], 3, 18, 0.45);
  crackLines(g, w, h, 30, 'rgba(16,22,10,0.5)', 1.2, 26);
  grain(g, w, h, 3200, ['#5d6e3e', '#232f16'], 0.7, 2.0, 0.7);
}, 3, 3);

/* derived PBR maps: normal (from luminance) + roughness variation */
const TEX_N = {}, TEX_R = {};
function derivePBR(key, strength, roughBase) {
  TEX_N[key] = normalFromTex(TEX[key], strength);
  TEX_R[key] = roughFromTex(TEX[key], roughBase);
}
derivePBR('dirt', 0.38, 150);
derivePBR('asphalt', 0.42, 175);
derivePBR('brick', 0.5, 145);
derivePBR('concrete', 0.38, 165);
derivePBR('stone', 0.55, 175);
derivePBR('wood', 0.45, 170);
derivePBR('roof', 0.5, 175);
derivePBR('rust', 0.55, 155);
derivePBR('carPaint', 0.32, 38);
derivePBR('sandbag', 0.6, 195);
derivePBR('cloth', 0.28, 195);
derivePBR('skin', 0.35, 200);
derivePBR('bark', 0.55, 215);
derivePBR('tire', 0.6, 210);
derivePBR('moss', 0.5, 200);

function labelTexture(text, color) {
  return canvasTex(512, 128, (g, w, h) => {
    g.clearRect(0, 0, w, h);
    g.fillStyle = 'rgba(10,12,16,0.72)';
    g.beginPath();
    if (g.roundRect) g.roundRect(6, 14, w - 12, h - 28, 18); else g.rect(6, 14, w - 12, h - 28);
    g.fill();
    g.strokeStyle = 'rgba(255,255,255,0.25)'; g.lineWidth = 3; g.stroke();
    g.font = '900 58px system-ui, Arial';
    g.textAlign = 'center'; g.textBaseline = 'middle';
    g.shadowColor = 'rgba(0,0,0,0.9)'; g.shadowBlur = 12;
    g.fillStyle = color || '#ffd98a';
    g.fillText(text, w / 2, h / 2 + 2);
  });
}

/* shared materials */
function std(o) { return new THREE.MeshStandardMaterial(o); }
const MAT = {
  brick: std({ map: TEX.brick, normalMap: TEX_N.brick, normalScale: new THREE.Vector2(0.9, 0.9), roughnessMap: TEX_R.brick, roughness: 1 }),
  concrete: std({ map: TEX.concrete, normalMap: TEX_N.concrete, normalScale: new THREE.Vector2(0.65, 0.65), roughnessMap: TEX_R.concrete, roughness: 1 }),
  stone: std({ map: TEX.stone, normalMap: TEX_N.stone, normalScale: new THREE.Vector2(1, 1), roughnessMap: TEX_R.stone, roughness: 1 }),
  wood: std({ map: TEX.wood, normalMap: TEX_N.wood, normalScale: new THREE.Vector2(0.7, 0.7), roughnessMap: TEX_R.wood, roughness: 1 }),
  barn: std({ map: TEX.wood, color: 0xa85a44, normalMap: TEX_N.wood, normalScale: new THREE.Vector2(0.7, 0.7), roughnessMap: TEX_R.wood, roughness: 1 }),
  burnt: std({ color: 0x1b1917, roughness: 1 }),
  roof: std({ map: TEX.roof, normalMap: TEX_N.roof, normalScale: new THREE.Vector2(0.85, 0.85), roughnessMap: TEX_R.roof, roughness: 1 }),
  roofDark: std({ color: 0x232326, roughness: 0.9 }),
  metalDark: std({ color: 0x2c2f34, roughness: 0.55, metalness: 0.75 }),
  metalGrey: std({ color: 0x8a9099, roughness: 0.35, metalness: 0.9 }),
  rust: std({ map: TEX.rust, normalMap: TEX_N.rust, normalScale: new THREE.Vector2(0.9, 0.9), roughnessMap: TEX_R.rust, roughness: 1, metalness: 0.35 }),
  glassDark: std({ color: 0x11161d, roughness: 0.12, metalness: 0.85 }),
  tire: std({ map: TEX.tire, normalMap: TEX_N.tire, normalScale: new THREE.Vector2(0.7, 0.7), roughnessMap: TEX_R.tire, color: 0xcccccc, roughness: 1 }),
  bark: std({ map: TEX.bark, normalMap: TEX_N.bark, normalScale: new THREE.Vector2(0.9, 0.9), roughnessMap: TEX_R.bark, roughness: 1 }),
  sandbag: std({ map: TEX.sandbag, normalMap: TEX_N.sandbag, normalScale: new THREE.Vector2(1.1, 1.1), roughnessMap: TEX_R.sandbag, roughness: 1 }),
  rock: std({ color: 0x55524c, roughness: 1, flatShading: true }),
  winLit: std({ map: TEX.windowLit, emissiveMap: TEX.windowLit, emissive: 0xffc478, emissiveIntensity: 1.25, roughness: 0.4 }),
  winDark: std({ map: TEX.windowDark, roughness: 0.22, metalness: 0.35 }),
  lampHead: std({ color: 0x59431c, emissive: 0xffc478, emissiveIntensity: 2.4 }),
  invisible: new THREE.MeshBasicMaterial({ visible: false }),
  flame: new THREE.MeshBasicMaterial({ map: TEX.flame, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide })
};
const wallMatFor = {
  brick: MAT.brick, concrete: MAT.concrete, stone: MAT.stone,
  wood: MAT.wood, barn: MAT.barn, burnt: MAT.burnt,
  safe: MAT.concrete, gas: MAT.concrete, church: MAT.stone,
  mausoleum: MAT.stone, house: MAT.brick
};

/* ================= collision world ================= */
const rectColliders = [];   // {minX,maxX,minZ,maxZ}
const circleColliders = []; // {x,z,r}
const shootEnv = [];        // meshes for bullet raycast
function addRectCollider(x, z, w, d) {
  rectColliders.push({ minX: x - w / 2, maxX: x + w / 2, minZ: z - d / 2, maxZ: z + d / 2 });
}
function collideCircle(pos, r) {
  for (let i = 0; i < rectColliders.length; i++) {
    const b = rectColliders[i];
    const cx = clamp(pos.x, b.minX, b.maxX), cz = clamp(pos.z, b.minZ, b.maxZ);
    let dx = pos.x - cx, dz = pos.z - cz;
    const d2 = dx * dx + dz * dz;
    if (d2 < r * r) {
      if (d2 > 0.00001) {
        const d = Math.sqrt(d2);
        pos.x = cx + dx / d * r; pos.z = cz + dz / d * r;
      } else {
        const l = Math.abs(pos.x - b.minX), rr2 = Math.abs(pos.x - b.maxX);
        const tp = Math.abs(pos.z - b.minZ), bt = Math.abs(pos.z - b.maxZ);
        const m = Math.min(l, rr2, tp, bt);
        if (m === l) pos.x = b.minX - r; else if (m === rr2) pos.x = b.maxX + r;
        else if (m === tp) pos.z = b.minZ - r; else pos.z = b.maxZ + r;
      }
    }
  }
  for (let i = 0; i < circleColliders.length; i++) {
    const c = circleColliders[i];
    const dx = pos.x - c.x, dz = pos.z - c.z;
    const d = Math.hypot(dx, dz), min = r + c.r;
    if (d > 0.0001 && d < min) { pos.x = c.x + dx / d * min; pos.z = c.z + dz / d * min; }
  }
  pos.x = clamp(pos.x, 1.2, WORLD_W - 1.2);
  pos.z = clamp(pos.z, 1.2, WORLD_D - 1.2);
}
function pointBlocked(x, z, pad) {
  pad = pad || 0;
  for (const b of rectColliders) {
    if (x > b.minX - pad && x < b.maxX + pad && z > b.minZ - pad && z < b.maxZ + pad) return true;
  }
  return false;
}
function segmentBlocked(a, b) {
  const d = Math.hypot(b.x - a.x, b.z - a.z);
  const steps = Math.max(1, Math.ceil(d / 1.5));
  for (let i = 1; i < steps; i++) {
    const f = i / steps;
    if (pointBlocked(lerp(a.x, b.x, f), lerp(a.z, b.z, f), 0.12)) return true;
  }
  return false;
}

/* ================= build the town ================= */
const worldGroup = new THREE.Group();
scene.add(worldGroup);
const flamesFx = [];   // {m1,m2,ph}
const lampFx = [];     // {mat(sprite),headMat,faulty,ph}
const FIRE_POS = [];

function shadowed(mesh) { mesh.castShadow = true; mesh.receiveShadow = true; return mesh; }

function buildGround() {
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(WORLD_W, WORLD_D), std({ map: TEX.dirt, normalMap: TEX_N.dirt, normalScale: new THREE.Vector2(0.75, 0.75), roughnessMap: TEX_R.dirt, roughness: 1 }));
  ground.rotation.x = -Math.PI / 2;
  ground.position.set(WORLD_W / 2, 0, WORLD_D / 2);
  ground.receiveShadow = true;
  worldGroup.add(ground);
  shootEnv.push(ground);

  const roadH = new THREE.Mesh(new THREE.PlaneGeometry(WORLD_W, 12), std({ map: TEX.asphalt, roughness: 0.94 }));
  TEX.asphalt.repeat.set(1, 1);
  roadH.material.map = TEX.asphalt.clone();
  roadH.material.map.repeat.set(26, 1.4);
  roadH.material.map.needsUpdate = true;
  roadH.material.normalMap = TEX_N.asphalt.clone();
  roadH.material.normalMap.repeat.set(26, 1.4);
  roadH.material.normalMap.needsUpdate = true;
  roadH.material.normalScale = new THREE.Vector2(0.45, 0.45);
  roadH.material.roughnessMap = TEX_R.asphalt.clone();
  roadH.material.roughnessMap.repeat.set(26, 1.4);
  roadH.material.roughnessMap.needsUpdate = true;
  roadH.rotation.x = -Math.PI / 2;
  roadH.position.set(WORLD_W / 2, 0.02, 90);
  roadH.receiveShadow = true;
  worldGroup.add(roadH); shootEnv.push(roadH);

  const roadVTex = TEX.asphalt.clone();
  roadVTex.repeat.set(1.4, 19); roadVTex.needsUpdate = true;
  const roadV = new THREE.Mesh(new THREE.PlaneGeometry(12, WORLD_D), std({ map: roadVTex, normalMap: TEX_N.asphalt.clone(), normalScale: new THREE.Vector2(0.45, 0.45), roughness: 1 }));
  roadV.material.normalMap.repeat.set(1.4, 19);
  roadV.material.normalMap.needsUpdate = true;
  roadV.material.roughnessMap = TEX_R.asphalt.clone();
  roadV.material.roughnessMap.repeat.set(1.4, 19);
  roadV.material.roughnessMap.needsUpdate = true;
  roadV.rotation.x = -Math.PI / 2;
  roadV.position.set(120, 0.021, WORLD_D / 2);
  roadV.receiveShadow = true;
  worldGroup.add(roadV); shootEnv.push(roadV);

  // faded centre dashes + edge lines
  {
    const dashMat = std({ color: 0xbfa35a, roughness: 0.9 });
    const dashGeoH = new THREE.PlaneGeometry(2.6, 0.2); dashGeoH.rotateX(-Math.PI / 2);
    const dashGeoV = new THREE.PlaneGeometry(0.2, 2.6); dashGeoV.rotateX(-Math.PI / 2);
    const spotsH = [], spotsV = [];
    for (let x = 4; x < WORLD_W; x += 6) if (x < 106 || x > 134) spotsH.push(x);
    for (let z = 4; z < WORLD_D; z += 6) if (z < 76 || z > 104) spotsV.push(z);
    const dm = new THREE.Matrix4();
    const dashesH = new THREE.InstancedMesh(dashGeoH, dashMat, spotsH.length);
    spotsH.forEach((x, i) => { dm.makeTranslation(x, 0.035, 90); dashesH.setMatrixAt(i, dm); });
    dashesH.instanceMatrix.needsUpdate = true;
    dashesH.receiveShadow = true;
    worldGroup.add(dashesH);
    const dashesV = new THREE.InstancedMesh(dashGeoV, dashMat, spotsV.length);
    spotsV.forEach((z, i) => { dm.makeTranslation(120, 0.035, z); dashesV.setMatrixAt(i, dm); });
    dashesV.instanceMatrix.needsUpdate = true;
    dashesV.receiveShadow = true;
    worldGroup.add(dashesV);
    const edgeMat = std({ color: 0x8f8a7c, roughness: 0.95 });
    const e1 = new THREE.Mesh(new THREE.PlaneGeometry(WORLD_W, 0.18), edgeMat);
    e1.rotation.x = -Math.PI / 2; e1.position.set(WORLD_W / 2, 0.03, 84.7);
    const e2 = e1.clone(); e2.position.z = 95.3;
    const e3 = new THREE.Mesh(new THREE.PlaneGeometry(0.18, WORLD_D), edgeMat);
    e3.rotation.x = -Math.PI / 2; e3.position.set(114.7, 0.03, WORLD_D / 2);
    const e4 = e3.clone(); e4.position.x = 125.3;
    [e1, e2, e3, e4].forEach(e5 => { e5.receiveShadow = true; worldGroup.add(e5); });
  }

  // concrete curbs (segments stop at the crossroads)
  {
    const curbMat = MAT.concrete;
    function curb(x, z, wdt, dep) {
      const m = new THREE.Mesh(new THREE.BoxGeometry(wdt, 0.14, dep), curbMat);
      m.position.set(x, 0.07, z);
      m.receiveShadow = true;
      worldGroup.add(m);
    }
    curb(57, 84.3, 114, 0.35); curb(183, 84.3, 114, 0.35);
    curb(57, 95.7, 114, 0.35); curb(183, 95.7, 114, 0.35);
    curb(113.7, 42, 0.35, 84); curb(113.7, 138, 0.35, 84);
    curb(126.3, 42, 0.35, 84); curb(126.3, 138, 0.35, 84);
  }
  // zebra crossings next to the crossroads
  {
    const zebraMat = std({ color: 0xb3aea2, roughness: 0.95 });
    const zgH = new THREE.PlaneGeometry(0.55, 3.4); zgH.rotateX(-Math.PI / 2);
    const zgV = new THREE.PlaneGeometry(3.4, 0.55); zgV.rotateX(-Math.PI / 2);
    const dm2 = new THREE.Matrix4();
    const spotsHW = [], spotsHN = [];
    [110.5, 129.5].forEach(cx => { for (let z = 86.2; z <= 93.8; z += 1.9) spotsHW.push([cx, z]); });
    [86.5, 93.5].forEach(cz => { for (let x = 116.2; x <= 123.8; x += 1.9) spotsHN.push([x, cz]); });
    const zm1 = new THREE.InstancedMesh(zgH, zebraMat, spotsHW.length);
    spotsHW.forEach((sp2, i) => { dm2.makeTranslation(sp2[0], 0.032, sp2[1]); zm1.setMatrixAt(i, dm2); });
    zm1.instanceMatrix.needsUpdate = true; zm1.receiveShadow = true;
    worldGroup.add(zm1);
    const zm2 = new THREE.InstancedMesh(zgV, zebraMat, spotsHN.length);
    spotsHN.forEach((sp2, i) => { dm2.makeTranslation(sp2[0], 0.032, sp2[1]); zm2.setMatrixAt(i, dm2); });
    zm2.instanceMatrix.needsUpdate = true; zm2.receiveShadow = true;
    worldGroup.add(zm2);
  }
  // manholes + rain puddles
  {
    const manGeo = new THREE.CircleGeometry(0.5, 20); manGeo.rotateX(-Math.PI / 2);
    const manMat = std({ color: 0x1d1f24, roughness: 0.55, metalness: 0.65 });
    const manSpots = [[30, 92], [76, 88], [170, 93], [214, 89], [118, 30], [122, 66], [117, 120], [124, 158], [52, 95], [196, 86]];
    const manMesh = new THREE.InstancedMesh(manGeo, manMat, manSpots.length);
    const mm4 = new THREE.Matrix4();
    manSpots.forEach((sp2, i) => { mm4.makeTranslation(sp2[0], 0.032, sp2[1]); manMesh.setMatrixAt(i, mm4); });
    manMesh.instanceMatrix.needsUpdate = true;
    manMesh.receiveShadow = true;
    worldGroup.add(manMesh);
    const pudMat = std({ color: 0x101a26, roughness: 0.06, metalness: 0.4, transparent: true, opacity: 0.88 });
    const pudGeo = new THREE.CircleGeometry(1, 24); pudGeo.rotateX(-Math.PI / 2);
    const pudSpots = [[64, 88, 3.2, 1.6], [150, 94, 4, 1.8], [121, 78, 1.6, 3.4], [118, 140, 1.8, 4], [86, 30, 3, 2], [180, 120, 3.4, 2], [40, 60, 2.6, 1.8], [210, 62, 3, 2]];
    const pudMesh = new THREE.InstancedMesh(pudGeo, pudMat, pudSpots.length);
    const pq = new THREE.Quaternion();
    pudSpots.forEach((sp2, i) => {
      mm4.compose(V3(sp2[0], 0.03, sp2[1]), pq, V3(sp2[2], 1, sp2[3]));
      pudMesh.setMatrixAt(i, mm4);
    });
    pudMesh.instanceMatrix.needsUpdate = true;
    pudMesh.receiveShadow = true;
    worldGroup.add(pudMesh);
  }

  // scattered stones & pebbles scattered by the wind (instanced photo-stone)
  {
    const pebGeo = new THREE.IcosahedronGeometry(0.16, 0);
    const peb = new THREE.InstancedMesh(pebGeo, MAT.stone, 420);
    const pm4 = new THREE.Matrix4(), pq2 = new THREE.Quaternion(), pe2 = new THREE.Euler();
    let pi = 0, pg = 0;
    while (pi < 420 && pg++ < 9000) {
      const px2 = srange(2, WORLD_W - 2), pz2 = srange(2, WORLD_D - 2);
      if (pz2 > 82 && pz2 < 98) continue;
      if (px2 > 112 && px2 < 128) continue;
      if (px2 > 16 && px2 < 52 && pz2 > 116 && pz2 < 152) continue;
      if (pointBlocked(px2, pz2, 0.5)) continue;
      const ps = srange(0.5, 2.6);
      pe2.set(Math.random() * TAU, Math.random() * TAU, Math.random() * TAU);
      pq2.setFromEuler(pe2);
      pm4.compose(V3(px2, 0.05 * ps, pz2), pq2, V3(ps, ps * rand(0.45, 0.7), ps * rand(0.7, 1.2)));
      peb.setMatrixAt(pi++, pm4);
    }
    peb.count = pi;
    peb.instanceMatrix.needsUpdate = true;
    peb.castShadow = true; peb.receiveShadow = true;
    worldGroup.add(peb);
  }

  // gravel courts & mossy patches (uploaded Gravel022 / Moss004 pack)
  {
    const fadeTex = canvasTex(256, 256, (g, w, h) => {
      const rg = g.createRadialGradient(128, 128, 30, 128, 128, 126);
      rg.addColorStop(0, '#ffffff'); rg.addColorStop(0.75, '#ffffff'); rg.addColorStop(1, '#000000');
      g.fillStyle = rg; g.fillRect(0, 0, w, h);
    });
    fadeTex.wrapS = fadeTex.wrapT = THREE.ClampToEdgeWrapping;
    function groundPatch(x, z, r, mat, y) {
      const geo = new THREE.PlaneGeometry(r * 2, r * 2, 36, 36);
      geo.rotateX(-Math.PI / 2);
      if (mat.aoMap) geo.setAttribute('uv2', geo.attributes.uv);
      const m = new THREE.Mesh(geo, mat);
      m.position.set(x, y || 0.03, z);
      m.receiveShadow = true;
      worldGroup.add(m);
      return m;
    }
    function cloneRep(t, rep) {
      if (!t) return null;
      const c = t.clone(); c.repeat.set(rep, rep); c.needsUpdate = true;
      return c;
    }
    function gravelMat(rep) {
      return std({
        map: cloneRep(TEX.gravel, rep),
        displacementMap: cloneRep(TEX.gravelDisp, rep),
        displacementScale: 0.14, displacementBias: -0.07,
        roughnessMap: cloneRep(TEX.gravelRough, rep),
        aoMap: cloneRep(TEX.gravelAO, rep),
        alphaMap: fadeTex, transparent: true, roughness: 1
      });
    }
    if (TEX.gravel) {
      groundPatch(204, 144, 20, gravelMat(15), 0.045);     // quarry floor
      groundPatch(127.5, 88, 3.6, gravelMat(3), 0.04);     // well plaza
      groundPatch(64.5, 74, 5.5, gravelMat(4.5), 0.035);   // safehouse yard
      groundPatch(164.5, 128, 7.5, gravelMat(6), 0.035);   // gas forecourt
      groundPatch(143.5, 53.5, 5, gravelMat(4), 0.035);    // church front path
      groundPatch(32, 37, 6, gravelMat(5), 0.035);         // cemetery around the mausoleum
    }
    function mossMat(rep) {
      return std({
        map: cloneRep(TEX.moss, rep),
        normalMap: cloneRep(TEX_N.moss, rep),
        normalScale: new THREE.Vector2(0.5, 0.5),
        roughnessMap: cloneRep(TEX.mossRough || TEX_R.moss, rep),
        alphaMap: fadeTex, transparent: true, roughness: 1
      });
    }
    groundPatch(14, 133, 4.5, mossMat(3), 0.05);           // pond shores
    groundPatch(52, 133, 4.5, mossMat(3), 0.05);
    groundPatch(33, 117, 4.5, mossMat(3), 0.05);
    groundPatch(33, 149, 4.5, mossMat(3), 0.05);
    groundPatch(127.5, 88, 2.4, mossMat(2), 0.055);        // damp ring at the well
    groundPatch(143.5, 51, 4, mossMat(3), 0.04);           // church base
    groundPatch(32, 35, 3.5, mossMat(2.5), 0.04);          // mausoleum base
  }

  // pond (west)
  const shore = new THREE.Mesh(new THREE.CircleGeometry(1, 36), std({ color: 0x4a4030, roughness: 1 }));
  shore.rotation.x = -Math.PI / 2; shore.scale.set(27.5, 17.5, 1);
  shore.position.set(33, 0.015, 133); shore.receiveShadow = true;
  worldGroup.add(shore);
  const pond = new THREE.Mesh(new THREE.CircleGeometry(1, 36),
    std({ color: 0x10222e, roughness: 0.12, metalness: 0.55, transparent: true, opacity: 0.96, emissive: 0x06121c }));
  pond.rotation.x = -Math.PI / 2; pond.scale.set(25, 15.5, 1);
  pond.position.set(33, 0.035, 133); pond.receiveShadow = true;
  worldGroup.add(pond); shootEnv.push(pond);

  // quarry floor (south-east)
  const quarry = new THREE.Mesh(new THREE.CircleGeometry(17, 36), std({ map: TEX.concrete, color: 0x9a938a, normalMap: TEX_N.concrete, normalScale: new THREE.Vector2(0.45, 0.45), roughness: 1 }));
  quarry.rotation.x = -Math.PI / 2; quarry.scale.set(1.35, 1, 1);
  quarry.position.set(204, 0.025, 144); quarry.receiveShadow = true;
  worldGroup.add(quarry); shootEnv.push(quarry);

  // cemetery mud patch
  const mud = new THREE.Mesh(new THREE.CircleGeometry(1, 36), std({ color: 0x33291d, roughness: 1 }));
  mud.rotation.x = -Math.PI / 2; mud.scale.set(26, 20, 1);
  mud.position.set(36, 0.018, 36); mud.receiveShadow = true;
  worldGroup.add(mud);

  // gradient night-sky dome (follows the player like the stars)
  const skyTex = canvasTex(1024, 512, (g, w, h) => {
    const gr = g.createLinearGradient(0, 0, 0, h);
    gr.addColorStop(0, '#04060f');
    gr.addColorStop(0.45, '#0a1226');
    gr.addColorStop(0.72, '#1d2c49');
    gr.addColorStop(0.9, '#3d4450');
    gr.addColorStop(1, '#5a4c3c');
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
    blotches(g, w, h, 170, ['#2a3a58', '#22314a', '#3d4c68', '#47597a'], 30, 150, 0.22);
    for (let i = 0; i < 500; i++) {
      g.fillStyle = 'rgba(215,228,255,' + rand(0.25, 0.85) + ')';
      g.fillRect(Math.random() * w, Math.random() * h * 0.62, rand(1, 2.2), rand(1, 2.2));
    }
  });
  skyTex.wrapS = THREE.RepeatWrapping; skyTex.wrapT = THREE.ClampToEdgeWrapping;
  const skyDome = new THREE.Mesh(new THREE.SphereGeometry(760, 24, 16), new THREE.MeshBasicMaterial({ map: skyTex, side: THREE.BackSide, fog: false, depthWrite: false }));
  skyDome.name = 'skyDome';
  skyDome.renderOrder = -10;
  scene.add(skyDome);

  // star dome + moon
  const starGeo = new THREE.BufferGeometry();
  const sp = [];
  for (let i = 0; i < 800; i++) {
    const a = rand(0, TAU), e = rand(0.12, 1.4), r = 520;
    sp.push(Math.cos(a) * Math.cos(e) * r, Math.sin(e) * r, Math.sin(a) * Math.cos(e) * r);
  }
  starGeo.setAttribute('position', new THREE.Float32BufferAttribute(sp, 3));
  const starCols = new Float32Array(sp.length);
  const starPhase = new Float32Array(800);
  for (let i = 0; i < 800; i++) {
    const b = rand(0.45, 1);
    starCols[i * 3] = 0.82 * b; starCols[i * 3 + 1] = 0.89 * b; starCols[i * 3 + 2] = 1.0 * b;
    starPhase[i] = rand(0, TAU);
  }
  starGeo.setAttribute('color', new THREE.BufferAttribute(starCols, 3));
  const stars = new THREE.Points(starGeo, new THREE.PointsMaterial({ vertexColors: true, size: 2.4, sizeAttenuation: false, transparent: true, opacity: 0.95, blending: THREE.AdditiveBlending, depthWrite: false, fog: false }));
  stars.userData.baseCols = starCols;
  stars.userData.phase = starPhase;
  stars.name = 'stars';
  scene.add(stars);
  const moonTex = canvasTex(256, 256, (g, w, h) => {
    g.clearRect(0, 0, w, h);
    const gr = g.createRadialGradient(108, 104, 10, 128, 128, 124);
    gr.addColorStop(0, '#f4f8ff'); gr.addColorStop(0.75, '#d7e2f2'); gr.addColorStop(1, '#b9c6dc');
    g.fillStyle = gr;
    g.beginPath(); g.arc(128, 128, 122, 0, TAU); g.fill();
    g.save();
    g.beginPath(); g.arc(128, 128, 122, 0, TAU); g.clip();
    blotches(g, w, h, 46, ['#aebdd2', '#c3d0e2'], 8, 44, 0.35);
    for (let i = 0; i < 170; i++) {
      const a = rand(0, TAU), rr = Math.sqrt(Math.random()) * 112;
      g.fillStyle = 'rgba(140,155,180,' + rand(0.15, 0.4) + ')';
      g.beginPath(); g.arc(128 + Math.cos(a) * rr, 128 + Math.sin(a) * rr, rand(1.5, 5), 0, TAU); g.fill();
    }
    g.restore();
  });
  moonTex.wrapS = moonTex.wrapT = THREE.ClampToEdgeWrapping;
  const moon = new THREE.Mesh(new THREE.CircleGeometry(16, 32), new THREE.MeshBasicMaterial({ map: moonTex, transparent: true, fog: false }));
  moon.name = 'moon';
  scene.add(moon);
  const moonHalo = new THREE.Sprite(new THREE.SpriteMaterial({ map: TEX.glow, color: 0xaec6ee, transparent: true, opacity: 0.35, fog: false, depthWrite: false }));
  moonHalo.scale.set(58, 58, 1);
  moonHalo.name = 'moonHalo';
  scene.add(moonHalo);
  const cloudGroup = new THREE.Group();
  cloudGroup.name = 'clouds';
  for (let i = 0; i < 9; i++) {
    const cm = new THREE.SpriteMaterial({ map: TEX.glow, color: 0x8fa3c4, transparent: true, opacity: rand(0.1, 0.2), depthWrite: false, fog: false });
    const cs = new THREE.Sprite(cm);
    cs.scale.set(rand(170, 310), rand(38, 66), 1);
    cs.position.set(rand(-420, 420), rand(150, 240), rand(-420, 420));
    cloudGroup.add(cs);
  }
  scene.add(cloudGroup);
}

const BUILDINGS = [
  // x,z,w,d,h,wallKey,type
  [33.5, 78, 17, 12, 6, 'brick', 'house'], [55.5, 78.5, 17.5, 11, 5.5, 'burnt', 'burnt'],
  [79, 78, 18, 12, 6.5, 'concrete', 'house'], [153, 78, 18, 12, 6, 'brick', 'house'],
  [175.5, 78.5, 17.5, 11, 5.5, 'burnt', 'burnt'], [199.5, 78, 18.5, 12, 6.5, 'brick', 'house'],
  [35.5, 104, 17.5, 12, 6, 'concrete', 'house'], [61, 104.5, 18, 11, 5.5, 'burnt', 'burnt'],
  [156, 104, 18, 12, 6.5, 'brick', 'house'], [183.5, 104.5, 17.5, 11, 6, 'concrete', 'house'],
  [206.5, 104, 18.5, 12, 6, 'brick', 'house'],
  [64.5, 59, 25, 18, 6.5, 'concrete', 'safe'],          // safehouse
  [143.5, 33, 23, 32, 9, 'stone', 'church'],            // church
  [164.5, 116.5, 29, 16.5, 5, 'concrete', 'gas'],       // gas station
  [205.5, 40, 31, 20, 7, 'barn', 'barn'],               // barn
  [32, 29.5, 14, 9.5, 4, 'stone', 'mausoleum'],         // mausoleum
  [137, 80.5, 12, 9, 5, 'brick', 'house'],              // town block NE of crossroads
  [103.5, 78.5, 13, 9, 5, 'burnt', 'burnt']             // burnt block NW
];
const winGeo = new THREE.PlaneGeometry(1.05, 1.35);
function addWindows(g, w, d, h, type, seed) {
  const litMat = MAT.winLit, darkMat = MAT.winDark;
  const faces = [
    { axis: 'z', sign: 1, len: w }, { axis: 'z', sign: -1, len: w },
    { axis: 'x', sign: 1, len: d }, { axis: 'x', sign: -1, len: d }
  ];
  const floors = Math.max(1, Math.floor(h / 3.2));
  faces.forEach((f, fi) => {
    const cols = Math.max(2, Math.floor(f.len / 3.4));
    for (let cxi = 0; cxi < cols; cxi++) {
      for (let fl = 0; fl < floors; fl++) {
        const along = -f.len / 2 + (cxi + 0.5) * (f.len / cols);
        const y = 1.9 + fl * 2.7;
        if (y > h - 0.8) continue;
        const hv = Math.abs(Math.sin(seed * 13.7 + fi * 31 + cxi * 7.3 + fl * 17.1) * 43758.5) % 1;
        let lit = false;
        if (type !== 'burnt') lit = type === 'safe' ? hv < 0.42 : hv < 0.15;
        const wm = new THREE.Mesh(winGeo, lit ? litMat : darkMat);
        if (f.axis === 'z') {
          wm.position.set(along, y, f.sign * (d / 2 + 0.04));
          if (f.sign < 0) wm.rotation.y = Math.PI;
        } else {
          wm.position.set(f.sign * (w / 2 + 0.04), y, along);
          wm.rotation.y = f.sign > 0 ? Math.PI / 2 : -Math.PI / 2;
        }
        g.add(wm);
        if (type === 'burnt' && hv < 0.5) { // boarded planks
          const plank = new THREE.Mesh(new THREE.BoxGeometry(1.3, 0.16, 0.05), MAT.wood);
          plank.position.copy(wm.position);
          plank.rotation.copy(wm.rotation);
          plank.rotateZ(rand(-0.5, 0.5));
          plank.translateZ(0.05);
          g.add(plank);
        }
      }
    }
  });
}
function buildBuildings() {
  function prismRoofGeo(span, len, rise) {
    const sh = new THREE.Shape();
    sh.moveTo(-span / 2, 0); sh.lineTo(span / 2, 0); sh.lineTo(0, rise); sh.closePath();
    const geo = new THREE.ExtrudeGeometry(sh, { depth: len, bevelEnabled: false });
    geo.translate(0, 0, -len / 2);
    return geo;
  }
  const roofPrismMat = (window.UVMaterials && MAT.roof.map) ? window.UVMaterials.cloneScaled(MAT.roof, 0.32, 0.32) : MAT.roof;
  BUILDINGS.forEach((bd, idx) => {
    const [x, z, w, d, h, wallKey, type] = bd;
    const g = new THREE.Group();
    g.position.set(x, 0, z);
    const sideBase = wallMatFor[wallKey] || MAT.brick;
    const side = (window.UVMaterials && sideBase.map) ? window.UVMaterials.wallVariant(sideBase, w, h, d) : sideBase;
    const roofM = type === 'church' ? MAT.roofDark : MAT.roof;
    const box = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), [side, side, roofM, side, side, side]);
    box.position.y = h / 2;
    shadowed(box);
    g.add(box);
    shootEnv.push(box);
    // cornice
    const cor = new THREE.Mesh(new THREE.BoxGeometry(w + 0.5, 0.35, d + 0.5), MAT.concrete);
    cor.position.y = h + 0.1; shadowed(cor); g.add(cor);
    // --- varied silhouettes: pitched roofs, setbacks, porches, ruins ---
    if (type === 'house' && idx % 3 !== 2 || type === 'safe' || type === 'barn') {
      const rh = type === 'barn' ? 2.6 : 1.9;
      const roof = new THREE.Mesh(prismRoofGeo(d + 1.4, w + 1.2, rh), roofPrismMat);
      roof.rotation.y = Math.PI / 2;
      roof.position.y = h + 0.18;
      shadowed(roof); g.add(roof); shootEnv.push(roof);
      const chim = new THREE.Mesh(new THREE.BoxGeometry(0.8, 1.7, 0.8), MAT.stone);
      chim.position.set(w * 0.27, h + rh * 0.62, 0); shadowed(chim); g.add(chim);
      const chimCap = new THREE.Mesh(new THREE.BoxGeometry(1.0, 0.18, 1.0), MAT.concrete);
      chimCap.position.set(w * 0.27, h + rh * 0.62 + 0.92, 0); g.add(chimCap);
    } else if (type === 'church') {
      const roof = new THREE.Mesh(prismRoofGeo(w + 1.4, d + 1.2, 3.4), roofPrismMat);
      roof.position.y = h + 0.18;
      shadowed(roof); g.add(roof); shootEnv.push(roof);
    } else if (type === 'house') {
      // flat-roof variant: stepped-back upper floor
      const setb = new THREE.Mesh(new THREE.BoxGeometry(w * 0.6, 2.4, d * 0.6), side);
      setb.position.set(w * 0.1, h + 1.2, -d * 0.08); shadowed(setb); g.add(setb);
      const setbCap = new THREE.Mesh(new THREE.BoxGeometry(w * 0.66, 0.25, d * 0.66), MAT.concrete);
      setbCap.position.set(w * 0.1, h + 2.45, -d * 0.08); shadowed(setbCap); g.add(setbCap);
    } else if (type === 'gas') {
      const plant = new THREE.Mesh(new THREE.BoxGeometry(4.2, 1.7, 3.2), side);
      plant.position.set(-w * 0.3, h + 0.85, -d * 0.15); shadowed(plant); g.add(plant);
      const vent = new THREE.Mesh(new THREE.CylinderGeometry(0.34, 0.4, 1.3, 10), MAT.metalDark);
      vent.position.set(w * 0.28, h + 0.65, -d * 0.25); shadowed(vent); g.add(vent);
    } else if (type === 'mausoleum') {
      const stepTop = new THREE.Mesh(new THREE.BoxGeometry(w * 0.55, 0.9, d * 0.55), MAT.stone);
      stepTop.position.y = h + 0.45; shadowed(stepTop); g.add(stepTop);
      [-1, 1].forEach(ps => {
        const pil = new THREE.Mesh(new THREE.BoxGeometry(0.55, h, 0.35), MAT.stone);
        pil.position.set(ps * w * 0.33, h / 2, d / 2 + 0.16); shadowed(pil); g.add(pil);
      });
    } else if (type === 'burnt') {
      for (let k = 0; k < 3; k++) {
        const stubH = srange(0.5, 1.7);
        const stub = new THREE.Mesh(new THREE.BoxGeometry(srange(1.6, 3.6), stubH, 0.5), side);
        stub.position.set(srange(-w / 2 + 2, w / 2 - 2), h + stubH / 2 - 0.05, (k % 2 ? -1 : 1) * (d / 2 - 0.25));
        shadowed(stub); g.add(stub);
      }
      const beam = new THREE.Mesh(new THREE.BoxGeometry(0.25, 0.25, d * 0.85), MAT.wood);
      beam.position.set(w * 0.15, 0.45, d / 2 + 1.1);
      beam.rotation.set(0.15, 0.4, 0.08);
      shadowed(beam); g.add(beam);
    }
    if ((type === 'house' || type === 'safe') && idx % 2 === 0) {
      // front porch: slanted slab on two posts over the door
      const porch = new THREE.Mesh(new THREE.BoxGeometry(w * 0.55, 0.12, 1.8), roofPrismMat);
      porch.position.set(0, 2.95, d / 2 + 0.85);
      porch.rotation.x = 0.38;
      shadowed(porch); g.add(porch);
      [-1, 1].forEach(ps => {
        const post = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 2.55, 8), MAT.wood);
        post.position.set(ps * w * 0.24, 1.27, d / 2 + 1.6);
        shadowed(post); g.add(post);
        circleColliders.push({ x: x + ps * w * 0.24, z: z + d / 2 + 1.6, r: 0.18 });
      });
    }
    if (type === 'house' && idx % 3 === 0) {
      // bay bump-out with its own slab roof
      const bay = new THREE.Mesh(new THREE.BoxGeometry(2.4, h * 0.52, 1.1), side);
      bay.position.set(w * 0.28, h * 0.26, d / 2 + 0.55);
      shadowed(bay); g.add(bay); shootEnv.push(bay);
      const bayRoof = new THREE.Mesh(new THREE.BoxGeometry(2.7, 0.16, 1.4), MAT.concrete);
      bayRoof.position.set(w * 0.28, h * 0.52 + 0.08, d / 2 + 0.55);
      shadowed(bayRoof); g.add(bayRoof);
      addRectCollider(x + w * 0.28, z + d / 2 + 0.55, 2.4, 1.1);
    }
    addWindows(g, w, d, h, type, idx * 3.7 + 1);
    // door on road-facing side
    const door = new THREE.Mesh(new THREE.BoxGeometry(1.4, 2.5, 0.12), MAT.wood);
    door.position.set(0, 1.25, d / 2 + 0.07);
    g.add(door);
    worldGroup.add(g);
    addRectCollider(x, z, w, d);

    if (type === 'church') {
      const tower = new THREE.Mesh(new THREE.BoxGeometry(6.5, 15, 6.5), (window.UVMaterials && MAT.stone.map) ? window.UVMaterials.wallVariant(MAT.stone, 6.5, 15, 6.5) : MAT.stone);
      tower.position.set(143.5, 7.5, 52); shadowed(tower);
      worldGroup.add(tower); shootEnv.push(tower);
      addRectCollider(143.5, 52, 6.5, 6.5);
      const spire = new THREE.Mesh(new THREE.ConeGeometry(5.2, 7, 4), MAT.roof);
      spire.position.set(143.5, 18.4, 52); spire.rotation.y = Math.PI / 4; shadowed(spire);
      worldGroup.add(spire);
      const crossMat = std({ color: 0xc9b98a, emissive: 0x8a6f30, emissiveIntensity: 0.7, metalness: 0.8, roughness: 0.4 });
      const cv = new THREE.Mesh(new THREE.BoxGeometry(0.18, 2.2, 0.18), crossMat);
      cv.position.set(143.5, 22.6, 52); worldGroup.add(cv);
      const ch = new THREE.Mesh(new THREE.BoxGeometry(1.3, 0.18, 0.18), crossMat);
      ch.position.set(143.5, 22.9, 52); worldGroup.add(ch);
      const rose = new THREE.Mesh(new THREE.CircleGeometry(1.5, 20),
        std({ map: TEX.rose, emissiveMap: TEX.rose, color: 0x553311, emissive: 0xffa050, emissiveIntensity: 1.15 }));
      rose.position.set(143.5, 6.4, 49.18); rose.rotation.y = Math.PI;
      worldGroup.add(rose);
    }
    if (type === 'gas') {
      // forecourt canopy south of the shop
      const canopy = new THREE.Mesh(new THREE.BoxGeometry(24, 0.35, 11), MAT.metalGrey);
      canopy.position.set(164.5, 4.4, 128); shadowed(canopy);
      worldGroup.add(canopy); shootEnv.push(canopy);
      const gasTex = canvasTex(1024, 160, (gc, w, h) => {
        gc.fillStyle = '#1e2229'; gc.fillRect(0, 0, w, h);
        gc.strokeStyle = '#b23a2e'; gc.lineWidth = 7; gc.strokeRect(9, 9, w - 18, h - 18);
        gc.textAlign = 'center';
        gc.fillStyle = '#ffd98a';
        gc.font = '900 84px system-ui, Arial';
        gc.fillText('GAS \u00b7 DIESEL', w / 2, 88);
        gc.font = '700 34px system-ui, Arial';
        gc.fillStyle = '#9fb4d8';
        gc.fillText('OPEN ALL NIGHT', w / 2, 132);
      });
      const gasSign = new THREE.Mesh(new THREE.BoxGeometry(10, 1.6, 0.18),
        std({ map: gasTex, emissiveMap: gasTex, emissive: 0xffca7a, emissiveIntensity: 0.55, roughness: 0.6 }));
      gasSign.position.set(164.5, 4.0, 124.85);
      worldGroup.add(gasSign);
      [[154, 123], [175, 123], [154, 133], [175, 133]].forEach(p => {
        const pillar = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 4.4, 8), MAT.metalDark);
        pillar.position.set(p[0], 2.2, p[1]); shadowed(pillar);
        worldGroup.add(pillar);
        circleColliders.push({ x: p[0], z: p[1], r: 0.3 });
      });
      [[159, 124], [170, 124]].forEach(p => {
        const pump = new THREE.Mesh(new THREE.BoxGeometry(0.9, 1.5, 0.6), std({ color: 0x8e2f26, roughness: 0.6, metalness: 0.3 }));
        pump.position.set(p[0], 0.75, p[1]); shadowed(pump);
        worldGroup.add(pump); shootEnv.push(pump);
        addRectCollider(p[0], p[1], 0.9, 0.6);
      });
    }
    if (type === 'barn') {
      [-6, 0, 6].forEach(off => {
        const plank = new THREE.Mesh(new THREE.BoxGeometry(0.5, 4.6, 0.08), MAT.wood);
        plank.position.set(x + off, 2.3, z + d / 2 + 0.06);
        plank.rotation.z = off === 0 ? 0 : (off < 0 ? 0.7 : -0.7);
        worldGroup.add(plank);
      });
    }
  });
}
function makeSign(text, x, z, rotY, color) {
  const g = new THREE.Group();
  g.position.set(x, 0, z); g.rotation.y = rotY;
  const post = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.09, 2.6, 6), MAT.wood);
  post.position.y = 1.3; shadowed(post); g.add(post);
  const tex = canvasTex(512, 160, (gc, w, h) => {
    gc.fillStyle = '#20242a'; gc.fillRect(0, 0, w, h);
    gc.strokeStyle = color || '#e8b64c'; gc.lineWidth = 8; gc.strokeRect(10, 10, w - 20, h - 20);
    gc.font = '900 64px system-ui, Arial'; gc.textAlign = 'center'; gc.textBaseline = 'middle';
    gc.fillStyle = color || '#e8b64c';
    gc.fillText(text, w / 2, h / 2 + 2);
  });
  const board = new THREE.Mesh(new THREE.BoxGeometry(2.6, 0.85, 0.08),
    std({ map: tex, roughness: 0.8 }));
  board.position.y = 2.3; shadowed(board); g.add(board);
  worldGroup.add(g);
  circleColliders.push({ x, z, r: 0.18 });
}
function buildCars() {
  const specs = [
    [43, 88.5, 1.62, 0x6e2a24, 0], [83, 90.5, 1.53, 0x2e4a6e, 1], [150, 88, 1.59, 0x5a564e, 1],
    [195, 91, 1.51, 0x6e5630, 0], [118.5, 43, 0.04, 0x43523a, 1], [121.5, 125, -0.03, 0x5c4040, 2],
    [60, 92, 0.5, 0x3c3c40, 2], [172, 103, 0.9, 0x63362e, 1], [121, 64, 1.9, 0x33333a, 0],
    [25, 90, 1.58, 0x544832, 2], [205, 140, 0.8, 0x4a4d52, 1]
  ];
  function carProfile(pts, width, bevel) {
    const sh = new THREE.Shape();
    sh.moveTo(pts[0][0], pts[0][1]);
    for (let i = 1; i < pts.length; i++) sh.lineTo(pts[i][0], pts[i][1]);
    sh.closePath();
    const geo = new THREE.ExtrudeGeometry(sh, { depth: width, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 2, steps: 1 });
    geo.translate(0, 0, -width / 2);
    return geo;
  }
  const wheelGeo = new THREE.CylinderGeometry(0.34, 0.34, 0.26, 12);
  specs.forEach((s, idx) => {
    const [x, z, a, color, stage] = s;
    const g = new THREE.Group();
    g.position.set(x, 0, z); g.rotation.y = a;
    const paintMat = std({ map: TEX.carPaint, color: stage === 2 ? 0x4a4440 : color, normalMap: TEX_N.carPaint, normalScale: new THREE.Vector2(0.22, 0.22), roughnessMap: TEX_R.carPaint, roughness: stage === 2 ? 1.6 : 1.15, metalness: stage === 2 ? 0.15 : 0.45 });
    const bodyTex = TEX.carPaint.clone(); bodyTex.repeat.set(0.22, 0.5); bodyTex.needsUpdate = true;
    const bodyNorm = TEX_N.carPaint.clone(); bodyNorm.repeat.set(0.22, 0.5); bodyNorm.needsUpdate = true;
    const bodyRough = TEX_R.carPaint.clone(); bodyRough.repeat.set(0.22, 0.5); bodyRough.needsUpdate = true;
    const bodyPaint = paintMat.clone();
    bodyPaint.map = bodyTex; bodyPaint.normalMap = bodyNorm; bodyPaint.roughnessMap = bodyRough;
    bodyPaint.needsUpdate = true;
    const body = new THREE.Mesh(carProfile([[-2.2, 0.3], [-2.28, 0.72], [-1.9, 0.82], [1.85, 0.84], [2.24, 0.64], [2.22, 0.3]], 1.66, 0.06), bodyPaint);
    body.rotation.y = -Math.PI / 2;
    shadowed(body);
    g.add(body); shootEnv.push(body);
    const skirt = new THREE.Mesh(new THREE.BoxGeometry(1.66, 0.26, 4.05), MAT.metalDark);
    skirt.position.y = 0.28; shadowed(skirt); g.add(skirt);
    const cabin = new THREE.Mesh(carProfile([[-1.2, 0.8], [-0.62, 1.3], [0.45, 1.34], [1.08, 0.82]], 1.48, 0.07), stage === 2 ? MAT.burnt : MAT.glassDark);
    cabin.rotation.y = -Math.PI / 2;
    if (stage === 2) { cabin.scale.y = 0.66; cabin.position.y = 0.24; }
    shadowed(cabin);
    g.add(cabin); shootEnv.push(cabin);
    if (stage < 2) {
      const roof = new THREE.Mesh(new THREE.BoxGeometry(1.56, 0.06, 1.18), bodyPaint);
      roof.position.set(0, 1.36, -0.08); g.add(roof);
    }
    const bumperF = new THREE.Mesh(new THREE.BoxGeometry(1.74, 0.17, 0.16), MAT.metalDark);
    bumperF.position.set(0, 0.44, 2.26); g.add(bumperF);
    const bumperR = bumperF.clone(); bumperR.position.z = -2.28; g.add(bumperR);
    [-1, 1].forEach(ms => {
      const mirror = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.13, 0.17), MAT.metalDark);
      mirror.position.set(ms * 0.9, 1.16, 0.58); g.add(mirror);
    });
    const wy = [ [0.82, 1.38], [-0.82, 1.38], [0.82, -1.38], [-0.82, -1.38] ];
    wy.forEach((wp, wi) => {
      if (stage === 2 && wi === 0) return;
      const wheel = new THREE.Mesh(wheelGeo, stage === 2 ? MAT.burnt : MAT.tire);
      wheel.rotation.z = Math.PI / 2;
      wheel.position.set(wp[0], 0.34, wp[1]);
      wheel.castShadow = true;
      g.add(wheel);
      const hub = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.16, 0.28, 10), MAT.metalGrey);
      hub.rotation.z = Math.PI / 2;
      hub.position.copy(wheel.position);
      g.add(hub);
    });
    const hl = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.14, 0.06),
      std({ color: 0x8a8578, emissive: 0x554c34, emissiveIntensity: 0.4, roughness: 0.3 }));
    hl.position.set(-0.5, 0.66, 2.3); g.add(hl);
    const hl2 = hl.clone(); hl2.position.x = 0.5; g.add(hl2);
    if (stage >= 1 && idx % 2 === 0) { // door ajar
      const door = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.55, 1.05), bodyPaint);
      door.position.set(-0.98, 0.66, 0.75);
      door.rotation.y = -0.7;
      g.add(door);
    }
    if (stage === 2) g.rotation.z = 0.035;
    worldGroup.add(g);
    // colliders along length (forward = +Z local → world (sin a, cos a))
    const fx = Math.sin(a), fz = Math.cos(a);
    [-1.45, 0, 1.45].forEach(off => {
      circleColliders.push({ x: x + fx * off, z: z + fz * off, r: 0.98 });
    });
  });
}
function makeDeadTree(s) {
  const g = new THREE.Group();
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.24, 3.4, 7), MAT.bark);
  trunk.position.y = 1.7; trunk.rotation.z = srange(-0.09, 0.09);
  shadowed(trunk); g.add(trunk); shootEnv.push(trunk);
  const nb = 3 + Math.floor(srand() * 3);
  for (let i = 0; i < nb; i++) {
    const pivot = new THREE.Group();
    pivot.position.set(0, srange(2.2, 3.2), 0);
    pivot.rotation.y = srange(0, TAU);
    pivot.rotation.z = srange(0.55, 1.15);
    const br = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.07, 1.7, 5), MAT.bark);
    br.position.y = 0.85;
    br.castShadow = true;
    pivot.add(br);
    g.add(pivot);
  }
  g.scale.setScalar(s);
  return g;
}
function buildProps() {
  // dead trees (open areas + a few in the graveyard)
  let placedTrees = 0, guard = 0;
  while (placedTrees < 58 && guard++ < 900) {
    const x = srange(4, WORLD_W - 4), z = srange(4, WORLD_D - 4);
    if (z > 82 && z < 98) continue;
    if (x > 112 && x < 128) continue;
    if (pointBlocked(x, z, 3)) continue;
    if (Math.hypot(x - 36, z - 36) < 24) continue;
    const tree = makeDeadTree(srange(0.8, 1.5));
    tree.position.set(x, 0, z);
    tree.rotation.y = srange(0, TAU);
    worldGroup.add(tree);
    circleColliders.push({ x, z, r: 0.3 });
    placedTrees++;
  }
  [[22, 24], [50, 48], [44, 22], [56, 40]].forEach(p => {
    const tree = makeDeadTree(srange(1.1, 1.5));
    tree.position.set(p[0], 0, p[1]);
    tree.rotation.y = srange(0, TAU);
    worldGroup.add(tree);
    circleColliders.push({ x: p[0], z: p[1], r: 0.3 });
  });

  // tombstones (instanced)
  const tombGeo = new THREE.BoxGeometry(0.65, 0.95, 0.14);
  const tombs = [];
  for (let gx = 18; gx < 56; gx += 3.4) {
    for (let gz = 20; gz < 54; gz += 4) {
      if (srand() < 0.32) continue;
      if (pointBlocked(gx, gz, 1)) continue;
      if (Math.abs(gz - 37) < 2.2) continue; // entrance path
      tombs.push({ x: gx + srange(-0.8, 0.8), z: gz + srange(-0.8, 0.8) });
    }
  }
  const tombMesh = new THREE.InstancedMesh(tombGeo, MAT.stone, tombs.length);
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler(), v = new THREE.Vector3(), sc = new THREE.Vector3();
  tombs.forEach((t2, i) => {
    e.set(srange(-0.12, 0.12), srange(-0.35, 0.35) + Math.PI / 2, 0);
    q.setFromEuler(e);
    const s = srange(0.8, 1.3);
    v.set(t2.x, 0.42 * s, t2.z); sc.set(s, s, s);
    m4.compose(v, q, sc);
    tombMesh.setMatrixAt(i, m4);
  });
  tombMesh.instanceMatrix.needsUpdate = true;
  tombMesh.castShadow = true;
  worldGroup.add(tombMesh);

  // iron cemetery fence with east gate gap (z 33.5..40.5)
  const fenceMat = MAT.metalDark;
  function fenceRun(x1, z1, x2, z2) {
    const len = Math.hypot(x2 - x1, z2 - z1);
    const ang = Math.atan2(x2 - x1, z2 - z1);
    const rail = new THREE.Group();
    [0.55, 1.15].forEach(hh => {
      const bar = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.07, len), fenceMat);
      bar.position.y = hh;
      rail.add(bar);
    });
    const posts = Math.floor(len / 1.6);
    for (let i = 0; i <= posts; i++) {
      const p = new THREE.Mesh(new THREE.BoxGeometry(0.09, 1.35, 0.09), fenceMat);
      p.position.set(0, 0.66, -len / 2 + (len / posts) * i);
      rail.add(p);
    }
    rail.position.set((x1 + x2) / 2, 0, (z1 + z2) / 2);
    rail.rotation.y = ang;
    worldGroup.add(rail);
    // collider as thin rect (axis-aligned runs only used here)
    if (Math.abs(z2 - z1) < 0.01) addRectCollider((x1 + x2) / 2, z1, len, 0.35);
    else addRectCollider(x1, (z1 + z2) / 2, 0.35, len);
  }
  fenceRun(12, 17, 60, 17);
  fenceRun(12, 55, 60, 55);
  fenceRun(12, 17, 12, 55);
  fenceRun(60, 17, 60, 33.5);
  fenceRun(60, 40.5, 60, 55);
  // gate posts + arch sign
  [33.5, 40.5].forEach(gz => {
    const post = new THREE.Mesh(new THREE.BoxGeometry(0.45, 2.6, 0.45), MAT.stone);
    post.position.set(60, 1.3, gz); shadowed(post);
    worldGroup.add(post);
    circleColliders.push({ x: 60, z: gz, r: 0.45 });
  });

  // crates
  const crateSpots = [
    [80, 64, 0], [85, 64.6, 0.4], [82.4, 59.6, 0], [82.6, 59.8, 1],
    [133, 102, 0.2], [142, 100, 0], [62, 109, 0.3], [184, 56, 0.1],
    [38, 118, 0.5], [210, 118, 0.2], [70, 70, 0]
  ];
  crateSpots.forEach(cs => {
    const crate = new THREE.Mesh(new THREE.BoxGeometry(1.15, 1.15, 1.15), MAT.wood);
    crate.position.set(cs[0], cs[2] ? 1.73 : 0.58, cs[1]);
    crate.rotation.y = cs[2] ? 0.4 : rand(0, 0.6);
    shadowed(crate);
    worldGroup.add(crate); shootEnv.push(crate);
    if (!cs[2]) circleColliders.push({ x: cs[0], z: cs[1], r: 0.82 });
  });

  // sandbag walls at the safehouse
  function sandbagWall(x, z, len, rotY) {
    const g2 = new THREE.Group();
    g2.position.set(x, 0, z); g2.rotation.y = rotY;
    for (let row = 0; row < 3; row++) {
      const seg = new THREE.Mesh(new THREE.BoxGeometry(len, 0.42, 0.85), MAT.sandbag);
      seg.position.y = 0.24 + row * 0.4;
      seg.position.x = (row % 2 ? 0.08 : -0.05);
      shadowed(seg);
      g2.add(seg); shootEnv.push(seg);
    }
    worldGroup.add(g2);
    const horiz = Math.abs(Math.sin(rotY)) < 0.5;
    if (horiz) addRectCollider(x, z, len, 1);
    else addRectCollider(x, z, 1, len);
    return g2;
  }
  sandbagWall(62, 72.5, 26, 0);          // south wall of the yard
  sandbagWall(48, 61, 20, Math.PI / 2);  // west wall

  // watchtower (safehouse corner)
  const tower = new THREE.Group();
  tower.position.set(80, 0, 66);
  [[-1.1, -1.1], [1.1, -1.1], [-1.1, 1.1], [1.1, 1.1]].forEach(p => {
    const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.13, 4.6, 6), MAT.wood);
    leg.position.set(p[0] * 0.85, 2.3, p[1] * 0.85);
    leg.rotation.z = -p[0] * 0.06; leg.rotation.x = p[1] * 0.06;
    shadowed(leg);
    tower.add(leg);
  });
  const deck = new THREE.Mesh(new THREE.BoxGeometry(3.1, 0.22, 3.1), MAT.wood);
  deck.position.y = 4.5; shadowed(deck); tower.add(deck);
  [[0, -1.45, 3.1, 0.12], [0, 1.45, 3.1, 0.12], [-1.45, 0, 0.12, 3.1], [1.45, 0, 0.12, 3.1]].forEach(r2 => {
    const rail2 = new THREE.Mesh(new THREE.BoxGeometry(r2[2], 0.55, r2[3]), MAT.wood);
    rail2.position.set(r2[0], 4.95, r2[1]);
    tower.add(rail2);
  });
  const troof = new THREE.Mesh(new THREE.ConeGeometry(2.9, 1.5, 4), MAT.roofDark);
  troof.position.y = 6.3; troof.rotation.y = Math.PI / 4; shadowed(troof);
  tower.add(troof);
  const tlamp = new THREE.Mesh(new THREE.SphereGeometry(0.14, 8, 8), MAT.lampHead);
  tlamp.position.y = 5.15; tower.add(tlamp);
  const tspot = new THREE.SpotLight(0xffd9a0, 1.1, 42, 0.62, 0.7, 1.1);
  tspot.position.set(0, 5.1, 0);
  const ttarget = new THREE.Object3D();
  ttarget.position.set(-14, 0, 16);
  tower.add(ttarget);
  tspot.target = ttarget;
  tower.add(tspot);
  worldGroup.add(tower);
  circleColliders.push({ x: 80, z: 66, r: 1.5 });

  // town well
  const well = new THREE.Group();
  well.position.set(127.5, 0, 88);
  const wellMat = (window.UVMaterials && MAT.stone.map) ? window.UVMaterials.cloneScaled(MAT.stone, 6, 1) : MAT.stone;
  const wbase = new THREE.Mesh(new THREE.CylinderGeometry(1.05, 1.15, 1.0, 14), wellMat);
  wbase.position.y = 0.5; shadowed(wbase); well.add(wbase); shootEnv.push(wbase);
  const wdark = new THREE.Mesh(new THREE.CircleGeometry(0.82, 14), std({ color: 0x0a0d12, roughness: 0.3 }));
  wdark.rotation.x = -Math.PI / 2; wdark.position.y = 0.96; well.add(wdark);
  [-0.95, 0.95].forEach(px => {
    const post = new THREE.Mesh(new THREE.BoxGeometry(0.16, 2.2, 0.16), MAT.wood);
    post.position.set(px, 1.1, 0); well.add(post);
  });
  const wroof = new THREE.Mesh(new THREE.ConeGeometry(1.9, 0.9, 4), MAT.roof);
  wroof.position.y = 2.55; wroof.rotation.y = Math.PI / 4; well.add(wroof);
  worldGroup.add(well);
  circleColliders.push({ x: 127.5, z: 88, r: 1.3 });

  // street lamps (4 corners of crossroads get real point lights)
  const lampSpots = [
    [112.5, 82.5, 1], [127.5, 82.5, 1], [112.5, 97.5, 1], [127.5, 97.5, 0],
    [50, 82.5, 0], [90, 97.5, 1], [150, 82.5, 0], [190, 97.5, 1],
    [112.5, 50, 0], [127.5, 135, 1], [112.5, 170, 0], [127.5, 20, 0]
  ];
  const poleGeo = new THREE.CylinderGeometry(0.07, 0.1, 4.6, 6);
  const headGeo = new THREE.SphereGeometry(0.17, 8, 8);
  lampSpots.forEach((ls, i) => {
    const g3 = new THREE.Group();
    g3.position.set(ls[0], 0, ls[1]);
    const style = i % 4; // 0 classic, 1 swan-neck curved, 2 vintage lantern, 3 broken
    g3.rotation.y = Math.atan2(120 - ls[0], 90 - ls[1]) + (style === 1 ? -Math.PI / 2 : 0);
    const headMat = MAT.lampHead.clone();
    let headPos = V3(0, 4.65, 0);
    if (style === 1) {
      const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.11, 3.6, 8), MAT.metalDark);
      pole.position.y = 1.8; pole.castShadow = true; g3.add(pole);
      const baseFlare = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.24, 0.5, 10), MAT.metalDark);
      baseFlare.position.y = 0.25; g3.add(baseFlare);
      const curve = new THREE.CatmullRomCurve3([V3(0, 3.5, 0), V3(0, 4.35, 0), V3(0.55, 4.75, 0), V3(1.25, 4.7, 0), V3(1.5, 4.35, 0)]);
      const arm = new THREE.Mesh(new THREE.TubeGeometry(curve, 16, 0.045, 6), MAT.metalDark);
      arm.castShadow = true; g3.add(arm);
      const drop = new THREE.Mesh(new THREE.CylinderGeometry(0.02, 0.02, 0.3, 6), MAT.metalDark);
      drop.position.set(1.5, 4.22, 0); g3.add(drop);
      const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.15, 10, 8), headMat);
      bulb.position.set(1.5, 4.02, 0); g3.add(bulb);
      const cap = new THREE.Mesh(new THREE.ConeGeometry(0.26, 0.16, 10), MAT.metalDark);
      cap.position.set(1.5, 4.22, 0); g3.add(cap);
      headPos = V3(1.5, 4.02, 0);
    } else if (style === 2) {
      const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.13, 3.1, 8), MAT.metalDark);
      pole.position.y = 1.55; pole.castShadow = true; g3.add(pole);
      const collar = new THREE.Mesh(new THREE.TorusGeometry(0.11, 0.03, 6, 12), MAT.metalDark);
      collar.rotation.x = Math.PI / 2; collar.position.y = 2.2; g3.add(collar);
      const glass = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.5, 0.36), headMat);
      glass.position.y = 3.45; g3.add(glass);
      const frameTop = new THREE.Mesh(new THREE.ConeGeometry(0.36, 0.28, 4), MAT.metalDark);
      frameTop.rotation.y = Math.PI / 4; frameTop.position.y = 3.84; g3.add(frameTop);
      const finial = new THREE.Mesh(new THREE.SphereGeometry(0.06, 8, 6), MAT.metalGrey);
      finial.position.y = 4.02; g3.add(finial);
      const sill = new THREE.Mesh(new THREE.BoxGeometry(0.44, 0.07, 0.44), MAT.metalDark);
      sill.position.y = 3.16; g3.add(sill);
      headPos = V3(0, 3.45, 0);
    } else if (style === 3) {
      const lean = new THREE.Group();
      lean.rotation.z = 0.34; lean.position.y = 0.1;
      const pole = new THREE.Mesh(poleGeo, MAT.metalDark);
      pole.position.y = 2.2; pole.castShadow = true; lean.add(pole);
      g3.add(lean);
      const deadHead = new THREE.Mesh(headGeo, std({ color: 0x3a3d40, roughness: 0.6, metalness: 0.4 }));
      deadHead.position.set(1.15, 0.16, 0.35); deadHead.castShadow = true; g3.add(deadHead);
      const shard = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.08, 0.3), MAT.metalDark);
      shard.position.set(0.7, 0.05, -0.3); shard.rotation.y = 0.7; g3.add(shard);
      worldGroup.add(g3);
      circleColliders.push({ x: ls[0], z: ls[1], r: 0.3 });
      return;
    } else {
      const pole = new THREE.Mesh(poleGeo, MAT.metalDark);
      pole.position.y = 2.3; pole.castShadow = true; g3.add(pole);
      const head = new THREE.Mesh(headGeo, headMat);
      head.position.y = 4.65; g3.add(head);
      const crown = new THREE.Mesh(new THREE.ConeGeometry(0.3, 0.2, 8), MAT.metalDark);
      crown.position.y = 4.88; g3.add(crown);
    }
    const smat = new THREE.SpriteMaterial({ map: TEX.glow, color: 0xffbf78, transparent: true, opacity: 0.5, depthWrite: false });
    const spr = new THREE.Sprite(smat);
    spr.scale.set(1.7, 1.7, 1); spr.position.copy(headPos);
    g3.add(spr);
    const coneMat = new THREE.MeshBasicMaterial({ color: 0xffb45e, transparent: true, opacity: 0.032, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
    const coneH = Math.max(1.5, headPos.y);
    const cone = new THREE.Mesh(new THREE.ConeGeometry(2.3, coneH, 18, 1, true), coneMat);
    cone.position.set(headPos.x, headPos.y - coneH / 2, headPos.z);
    g3.add(cone);
    if (ls[2] === 1 && i < 4) {
      const pl = new THREE.PointLight(0xffb45e, 1.25, 22, 1.5);
      pl.position.copy(headPos);
      pl.position.y -= 0.15;
      g3.add(pl);
    }
    worldGroup.add(g3);
    circleColliders.push({ x: ls[0], z: ls[1], r: 0.22 });
    lampFx.push({ headMat, smat, coneMat, faulty: ls[2] === 1, ph: rand(0, TAU) });
  });

  // grass tufts: instanced crossed blade cards
  {
    const gp = new THREE.BufferGeometry();
    gp.setAttribute('position', new THREE.BufferAttribute(new Float32Array([
      -0.5, 0, 0,   0.5, 0, 0,   0.5, 1, 0,   -0.5, 1, 0,
      0, 0, -0.5,   0, 0, 0.5,   0, 1, 0.5,   0, 1, -0.5
    ]), 3));
    gp.setAttribute('uv', new THREE.BufferAttribute(new Float32Array([
      0, 0, 1, 0, 1, 1, 0, 1,
      0, 0, 1, 0, 1, 1, 0, 1
    ]), 2));
    gp.setIndex([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7]);
    gp.computeVertexNormals();
    const tuftMat = std({ map: TEX.grassBlades, alphaTest: 0.35, side: THREE.DoubleSide, roughness: 1 });
    const tufts = new THREE.InstancedMesh(gp, tuftMat, 720);
    let ti = 0, tg = 0;
    while (ti < 720 && tg++ < 6000) {
      const x = srange(2, WORLD_W - 2), z = srange(2, WORLD_D - 2);
      if (z > 82 && z < 98) continue;
      if (x > 112 && x < 128) continue;
      if (pointBlocked(x, z, 0.6)) continue;
      e.set(0, srange(0, TAU), 0);
      q.setFromEuler(e);
      v.set(x, 0, z);
      sc.set(srange(0.55, 1.15), srange(0.35, 0.8), srange(0.55, 1.15));
      m4.compose(v, q, sc);
      tufts.setMatrixAt(ti, m4);
      tufts.setColorAt(ti, new THREE.Color().setHSL(0.19 + Math.random() * 0.05, rand(0.25, 0.5), rand(0.3, 0.6)));
      ti++;
    }
    tufts.count = ti;
    if (tufts.instanceColor) tufts.instanceColor.needsUpdate = true;
    tufts.instanceMatrix.needsUpdate = true;
    worldGroup.add(tufts);
  }

  // boulders
  const rockGeo = new THREE.DodecahedronGeometry(1, 0);
  for (let i = 0; i < 26; i++) {
    const nearQuarry = i < 12;
    const x = nearQuarry ? 204 + srange(-26, 26) : srange(4, WORLD_W - 4);
    const z = nearQuarry ? 144 + srange(-20, 20) : srange(4, WORLD_D - 4);
    if (!nearQuarry && ((z > 82 && z < 98) || (x > 112 && x < 128) || pointBlocked(x, z, 1))) continue;
    const r = srange(0.5, nearQuarry ? 2.2 : 1.2);
    const rock = new THREE.Mesh(rockGeo, MAT.rock);
    rock.position.set(x, r * 0.45, z);
    rock.scale.set(r, r * srange(0.6, 0.9), r);
    rock.rotation.set(srange(0, 3), srange(0, 3), srange(0, 3));
    shadowed(rock);
    worldGroup.add(rock);
    if (r > 0.9) circleColliders.push({ x, z, r: r * 0.85 });
  }

  // signs
  makeSign('GRAVEYARD', 63, 37, -Math.PI / 2, '#e8b64c');
  makeSign('DEEP WATER', 57, 122, 2.1, '#7ac4e8');
  makeSign('QUARRY', 188, 128, 2.8, '#e8b64c');
  makeSign('SAFEHOUSE →', 84, 76, -2.4, '#9fe8a8');
  makeSign('CHURCH', 116, 56, 0.4, '#ffb45e');
}

/* barrels & flames */
const barrelGeo = new THREE.CylinderGeometry(0.32, 0.34, 0.95, 14);
function buildBarrels() {
  const defs = [
    { x: 158.5, z: 118.5, kind: 'fuel' }, { x: 164.5, z: 120.5, kind: 'fuel' },
    { x: 197.5, z: 90.5, kind: 'fuel' }, { x: 129, z: 56, kind: 'fuel' },
    { x: 76, z: 69.5, kind: 'fire' }, { x: 116, z: 51, kind: 'fire' },
    { x: 209, z: 56, kind: 'fire' }, { x: 30, z: 121, kind: 'fire' }
  ];
  defs.forEach(def => {
    const g = new THREE.Group();
    g.position.set(def.x, 0, def.z);
    g.rotation.y = rand(0, TAU);
    const isFuel = def.kind === 'fuel';
    const bodyMat = isFuel
      ? std({ map: TEX.rust, color: 0xb04034, normalMap: TEX_N.rust, normalScale: new THREE.Vector2(0.9, 0.9), roughnessMap: TEX_R.rust, roughness: 1, metalness: 0.4 })
      : std({ map: TEX.rust, normalMap: TEX_N.rust, normalScale: new THREE.Vector2(0.9, 0.9), roughnessMap: TEX_R.rust, roughness: 1, metalness: 0.3 });
    const body = new THREE.Mesh(barrelGeo, bodyMat);
    body.position.y = 0.48; shadowed(body);
    g.add(body);
    body.userData.barrelKind = def.kind;
    shootEnv.push(body);
    [0.25, 0.7].forEach(hy => {
      const band = new THREE.Mesh(new THREE.TorusGeometry(0.335, 0.03, 6, 18), MAT.metalDark);
      band.rotation.x = Math.PI / 2;
      band.position.y = hy;
      g.add(band);
    });
    if (isFuel) {
      const stripe = new THREE.Mesh(new THREE.CylinderGeometry(0.345, 0.345, 0.16, 14, 1, true),
        std({ color: 0xe8b64c, roughness: 0.6 }));
      stripe.position.y = 0.48;
      g.add(stripe);
      const flabel = new THREE.Mesh(new THREE.PlaneGeometry(0.44, 0.15),
        new THREE.MeshBasicMaterial({ map: labelTexture('FUEL', '#ffd98a'), transparent: true }));
      flabel.position.set(0, 0.52, 0.348);
      g.add(flabel);
    } else {
      const coal = new THREE.Mesh(new THREE.CircleGeometry(0.27, 12),
        std({ color: 0x2a1408, emissive: 0xff5a18, emissiveIntensity: 1.6 }));
      coal.rotation.x = -Math.PI / 2; coal.position.y = 0.96;
      g.add(coal);
      const f1 = new THREE.Mesh(new THREE.PlaneGeometry(0.75, 1.05), MAT.flame);
      f1.position.y = 1.45;
      const f2 = f1.clone(); f2.rotation.y = Math.PI / 2;
      g.add(f1); g.add(f2);
      const smat = new THREE.SpriteMaterial({ map: TEX.glow, color: 0xff9a40, transparent: true, opacity: 0.35, depthWrite: false });
      const spr = new THREE.Sprite(smat);
      spr.scale.set(2.4, 2.4, 1); spr.position.y = 1.35;
      g.add(spr);
      flamesFx.push({ m1: f1, m2: f2, spr, ph: rand(0, TAU) });
      FIRE_POS.push({ x: def.x, z: def.z });
    }
    worldGroup.add(g);
    barrels.push({
      x: def.x, z: def.z, kind: def.kind, group: g, body,
      exploded: false, fuse: 0, bodyMat
    });
  });
}

/* decals (blood / scorch pools) */
const decalGeo = new THREE.CircleGeometry(1, 22);
const bloodMat = new THREE.MeshBasicMaterial({ map: TEX.blood, transparent: true, depthWrite: false });
const scorchMat = new THREE.MeshBasicMaterial({ map: TEX.scorch, transparent: true, depthWrite: false, opacity: 0.9 });
const decalPool = [];
let decalIdx = 0;
function initDecals() {
  for (let i = 0; i < 48; i++) {
    const m = new THREE.Mesh(decalGeo, bloodMat);
    m.rotation.x = -Math.PI / 2;
    m.visible = false;
    m.renderOrder = 2;
    scene.add(m);
    decalPool.push(m);
  }
}
function spawnDecal(x, z, r, scorch) {
  const m = decalPool[decalIdx++ % decalPool.length];
  m.material = scorch ? scorchMat : bloodMat;
  m.position.set(x, 0.04 + (decalIdx % 12) * 0.0012, z);
  m.rotation.z = rand(0, TAU);
  m.scale.set(r, r, 1);
  m.visible = true;
}
function clearDecals() { decalPool.forEach(m => { m.visible = false; }); }

/* ================= particles ================= */
const particles = [];
const partGeo = new THREE.BoxGeometry(1, 1, 1);
const partMats = {};
function partMat(color) {
  if (!partMats[color]) partMats[color] = new THREE.MeshBasicMaterial({ color });
  return partMats[color];
}
function burst(pos, color, count, speed, life, size, grav, spreadUp) {
  for (let i = 0; i < count; i++) {
    if (particles.length > 300) {
      const old = particles.shift();
      scene.remove(old.mesh);
    }
    const m = new THREE.Mesh(partGeo, partMat(color));
    const s = size * rand(0.5, 1.4);
    m.scale.set(s, s, s);
    m.position.copy(pos);
    const a = rand(0, TAU), e = rand(-0.4, spreadUp === false ? 0.5 : 1);
    const sp = speed * rand(0.3, 1);
    const vel = V3(Math.cos(a) * Math.cos(e) * sp, Math.sin(e) * sp + speed * 0.25, Math.sin(a) * Math.cos(e) * sp);
    scene.add(m);
    particles.push({ mesh: m, vel, life: life * rand(0.5, 1.1), maxLife: life, grav: grav || 0, drag: 0.92, baseSize: s, spin: V3(rand(-6, 6), rand(-6, 6), rand(-6, 6)) });
  }
}
function updateParticles(dt) {
  for (let i = particles.length - 1; i >= 0; i--) {
    const p = particles[i];
    p.life -= dt;
    if (p.life <= 0) { scene.remove(p.mesh); particles.splice(i, 1); continue; }
    p.vel.y -= p.grav * dt;
    const dr = Math.pow(p.drag, dt * 60);
    p.vel.multiplyScalar(dr);
    p.mesh.position.addScaledVector(p.vel, dt);
    const floorY = p.mesh.scale.y * 0.5;
    if (p.mesh.position.y < floorY && p.vel.y < 0) {
      p.mesh.position.y = floorY;
      p.vel.y *= -0.35;
      p.vel.x *= 0.7; p.vel.z *= 0.7;
    }
    p.mesh.rotation.x += p.spin.x * dt;
    p.mesh.rotation.y += p.spin.y * dt;
    const f = clamp(p.life / p.maxLife, 0, 1);
    p.mesh.scale.setScalar(Math.max(0.005, p.baseSize * (0.35 + 0.65 * f)));
  }
}
function clearParticles() {
  particles.forEach(p => scene.remove(p.mesh));
  particles.length = 0;
}

/* ================= audio (synthesized) ================= */
let AC = null, masterGain = null, noiseBuf = null, windStarted = false;
let __bus = null, busSfx = null, busFoley = null, busAmbience = null;
const _sfxCd = {};
function sfxReady(name, gapS) {
  const n = performance.now();
  if (_sfxCd[name] && n - _sfxCd[name] < gapS * 1000) return false;
  _sfxCd[name] = n;
  return true;
}
function busDest(kind) {
  if (kind === 'foley' && busFoley) return busFoley;
  if (kind === 'ambience' && busAmbience) return busAmbience;
  return busSfx || masterGain;
}
function busOut(kind, pan) {
  if (pan !== undefined && pan !== null && __bus) return __bus.pan(pan, busDest(kind));
  return busDest(kind);
}
function ensureAudio() {
  try {
    if (!AC) {
      AC = new (window.AudioContext || window.webkitAudioContext)();
      if (window.AudioBus) {
        __bus = new window.AudioBus(AC);
        busSfx = __bus.sfx; busFoley = __bus.foley; busAmbience = __bus.ambience;
        masterGain = __bus.master;
      } else {
        const comp = AC.createDynamicsCompressor();
        comp.threshold.value = -18; comp.ratio.value = 8;
        comp.connect(AC.destination);
        masterGain = AC.createGain(); masterGain.gain.value = 0.85;
        masterGain.connect(comp);
      }
      const len = AC.sampleRate;
      noiseBuf = AC.createBuffer(1, len, AC.sampleRate);
      const d = noiseBuf.getChannelData(0);
      for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    }
    if (AC.state === 'suspended') AC.resume();
    if (!windStarted) startWind();
  } catch (e) { AC = null; }
}
function playNoise(dur, freq, gainVal, type, rate, busKind, pan) {
  if (!AC || !noiseBuf) return;
  try {
    const src = AC.createBufferSource();
    src.buffer = noiseBuf;
    src.playbackRate.value = (rate || 1) * rand(0.92, 1.08);
    src.loop = true;
    const f = AC.createBiquadFilter(); f.type = type || 'lowpass'; f.frequency.value = freq;
    const g = AC.createGain();
    const t0 = AC.currentTime;
    g.gain.setValueAtTime(gainVal, t0);
    g.gain.exponentialRampToValueAtTime(0.001, t0 + dur);
    src.connect(f); f.connect(g); g.connect(busOut(busKind, pan));
    src.start(t0, Math.random() * 0.5);
    src.stop(t0 + dur + 0.05);
  } catch (e) {}
}
function playTone(freq, dur, gainVal, type, slideTo, delay, busKind, pan) {
  if (!AC) return;
  try {
    const t0 = AC.currentTime + (delay || 0);
    const o = AC.createOscillator(), g = AC.createGain();
    o.type = type || 'sine';
    o.frequency.setValueAtTime(freq, t0);
    if (slideTo) o.frequency.exponentialRampToValueAtTime(Math.max(20, slideTo), t0 + dur);
    g.gain.setValueAtTime(gainVal, t0);
    g.gain.exponentialRampToValueAtTime(0.001, t0 + dur);
    o.connect(g); g.connect(busOut(busKind, pan));
    o.start(t0); o.stop(t0 + dur + 0.05);
  } catch (e) {}
}
function startWind() {
  if (!AC || windStarted) return;
  windStarted = true;
  try {
    const src = AC.createBufferSource();
    src.buffer = noiseBuf; src.loop = true;
    const f = AC.createBiquadFilter(); f.type = 'bandpass'; f.frequency.value = 420; f.Q.value = 0.45;
    const g = AC.createGain(); g.gain.value = 0.045;
    const lfo = AC.createOscillator(); lfo.frequency.value = 0.09;
    const lfoG = AC.createGain(); lfoG.gain.value = 0.02;
    lfo.connect(lfoG); lfoG.connect(g.gain);
    src.connect(f); f.connect(g); g.connect(busDest('ambience'));
    src.start();
  } catch (e) {}
}
const SFX = {
  shotgun() {
    playNoise(0.32, 850, 0.95);
    playTone(130, 0.2, 0.5, 'triangle', 44);
    setTimeout(() => { playNoise(0.09, 1600, 0.22, 'bandpass', 0.8); }, 260); // pump
  },
  pistol() { playNoise(0.15, 2100, 0.55); playTone(230, 0.09, 0.3, 'triangle', 85); },
  dry() { playTone(750, 0.05, 0.16, 'square'); },
  reloadShotgun() {
    playTone(460, 0.06, 0.18, 'square');
    setTimeout(() => playNoise(0.08, 1400, 0.2, 'bandpass'), 220);
    setTimeout(() => playTone(300, 0.06, 0.2, 'square'), 520);
    setTimeout(() => { playNoise(0.09, 1600, 0.25, 'bandpass', 0.8); }, 760);
  },
  reloadPistol() {
    playTone(520, 0.05, 0.16, 'square');
    setTimeout(() => playTone(330, 0.05, 0.18, 'square'), 260);
  },
  switchW() { playTone(430, 0.06, 0.16, 'square'); playNoise(0.06, 1200, 0.12, 'bandpass'); },
  hit(crit) { if (!sfxReady('hit', 0.05)) return; playTone(crit ? 320 : 190, 0.09, crit ? 0.45 : 0.25, 'sawtooth', 75); },
  flesh() { playNoise(0.1, 500, 0.3); },
  hurt() { playTone(150, 0.18, 0.4, 'sawtooth', 60); playNoise(0.12, 480, 0.25); },
  step(sprint, crouch, surfaceFreq) { playNoise(0.07, surfaceFreq || 420, crouch ? 0.05 : (sprint ? 0.16 : 0.1), 'lowpass', 1, 'foley'); },
  jump() { playNoise(0.09, 700, 0.1); },
  land() { playNoise(0.12, 380, 0.22); },
  pickup() { playTone(660, 0.09, 0.22, 'sine'); setTimeout(() => playTone(990, 0.13, 0.2, 'sine'), 80); },
  explosion() { playNoise(0.9, 240, 1.0); playTone(85, 0.65, 0.85, 'sine', 28); },
  groan(v, pan) { if (!sfxReady('groan', 0.4)) return; playTone(rand(62, 100) * rand(0.94, 1.06), rand(0.5, 0.9), v, 'sawtooth', rand(42, 68), 0, 'sfx', pan); },
  sting() { playTone(98, 0.8, 0.35, 'sawtooth', 62); playTone(147, 0.8, 0.22, 'sawtooth', 96); },
  clear() { playTone(523, 0.18, 0.25, 'sine'); setTimeout(() => playTone(659, 0.18, 0.25, 'sine'), 140); setTimeout(() => playTone(784, 0.3, 0.28, 'sine'), 280); }
};

/* ================= weapons & viewmodels ================= */
const WEAPONS = {
  shotgun: { name: 'SHOTGUN', pellets: 7, damage: 17, spread: 0.045, rate: 0.85, mag: 6, reload: 1.7, range: 90, noise: 55, kick: 0.11 },
  pistol: { name: 'PISTOL', pellets: 1, damage: 36, spread: 0.006, rate: 0.24, mag: 12, reload: 1.15, range: 160, noise: 42, kick: 0.05 }
};
let weaponName = 'shotgun';
let mags = { shotgun: 6, pistol: 12 };
let reserves = { shotgun: 30, pistol: 60 };
let fireCd = 0, reloadT = 0, reloadDur = 1, switchT = 0, muzzleT = 0, recoil = 0;
let flashOn = true, crouchOn = false;

const vmGroup = new THREE.Group();
let vmShotgun, vmPistol, muzzleFlashMesh, muzzleRefShot, muzzleRefPistol;
function buildViewmodels() {
  const vmMetal = std({ map: TEX.rust, color: 0x596066, normalMap: TEX_N.rust, normalScale: new THREE.Vector2(0.5, 0.5), roughnessMap: TEX_R.rust, roughness: 0.85, metalness: 0.8 });
  const vmWood = std({ map: TEX.wood, color: 0x9a7a54, normalMap: TEX_N.wood, normalScale: new THREE.Vector2(0.5, 0.5), roughness: 0.8 });
  // shotgun
  vmShotgun = new THREE.Group();
  const recv = new THREE.Mesh(new THREE.BoxGeometry(0.085, 0.13, 0.5), vmMetal);
  vmShotgun.add(recv);
  const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.032, 0.032, 0.62, 10), vmMetal);
  barrel.rotation.x = Math.PI / 2;
  barrel.position.set(0, 0.035, -0.52);
  vmShotgun.add(barrel);
  const pump = new THREE.Mesh(new THREE.BoxGeometry(0.095, 0.09, 0.24), vmWood);
  pump.position.set(0, -0.035, -0.42);
  vmShotgun.add(pump);
  const stock = new THREE.Mesh(new THREE.BoxGeometry(0.075, 0.15, 0.34), vmWood);
  stock.position.set(0, -0.045, 0.34);
  stock.rotation.x = 0.32;
  vmShotgun.add(stock);
  const shellRed = std({ color: 0xa8231c, roughness: 0.35, metalness: 0.25 });
  const shellBrass = std({ color: 0xc9a24a, roughness: 0.3, metalness: 0.9 });
  for (let si = 0; si < 4; si++) {
    const shTube = new THREE.Group();
    const shBody = new THREE.Mesh(new THREE.CylinderGeometry(0.016, 0.016, 0.075, 8), shellRed);
    const shBase = new THREE.Mesh(new THREE.CylinderGeometry(0.017, 0.017, 0.02, 8), shellBrass);
    shBase.position.y = -0.045;
    shTube.add(shBody); shTube.add(shBase);
    shTube.position.set(0.052, -0.02, 0.24 + si * 0.07);
    vmShotgun.add(shTube);
  }
  const strap = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.012, 0.5), vmWood);
  strap.position.set(0, -0.105, -0.05);
  vmShotgun.add(strap);
  const sight = new THREE.Mesh(new THREE.BoxGeometry(0.015, 0.04, 0.015), vmMetal);
  sight.position.set(0, 0.085, -0.78);
  vmShotgun.add(sight);
  muzzleRefShot = new THREE.Object3D();
  muzzleRefShot.position.set(0, 0.035, -0.85);
  vmShotgun.add(muzzleRefShot);
  // pistol
  vmPistol = new THREE.Group();
  const slide = new THREE.Mesh(new THREE.BoxGeometry(0.065, 0.095, 0.36), vmMetal);
  slide.position.set(0, 0.02, -0.1);
  vmPistol.add(slide);
  const pbarrel = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.1, 8), vmMetal);
  pbarrel.rotation.x = Math.PI / 2;
  pbarrel.position.set(0, 0.03, -0.3);
  vmPistol.add(pbarrel);
  const grip = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.22, 0.11), vmWood);
  grip.position.set(0, -0.12, 0.06);
  grip.rotation.x = 0.38;
  vmPistol.add(grip);
  const guard = new THREE.Mesh(new THREE.TorusGeometry(0.045, 0.008, 6, 12, Math.PI), vmMetal);
  guard.position.set(0, -0.055, -0.08);
  guard.rotation.set(0, Math.PI / 2, Math.PI);
  vmPistol.add(guard);
  const hammer = new THREE.Mesh(new THREE.BoxGeometry(0.03, 0.05, 0.05), vmMetal);
  hammer.position.set(0, 0.085, 0.1);
  hammer.rotation.x = -0.4;
  vmPistol.add(hammer);
  muzzleRefPistol = new THREE.Object3D();
  muzzleRefPistol.position.set(0, 0.03, -0.38);
  vmPistol.add(muzzleRefPistol);

  vmGroup.add(vmShotgun); vmGroup.add(vmPistol);
  vmGroup.position.set(0.25, -0.22, -0.55);
  vmGroup.scale.setScalar(0.78);
  vmGroup.rotation.y = 0.02;
  camera.add(vmGroup);

  const flashMat = new THREE.SpriteMaterial({ map: TEX.flame, color: 0xffd9a0, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false });
  muzzleFlashMesh = new THREE.Sprite(flashMat);
  muzzleFlashMesh.scale.set(0.55, 0.55, 1);
  muzzleFlashMesh.visible = false;
  scene.add(muzzleFlashMesh);
}
let playerMeshParts = null, playerMuzzleRef = null;
function buildPlayerMesh() {
  const jacket = std({ map: TEX.cloth, color: 0x5a6148, normalMap: TEX_N.cloth, normalScale: new THREE.Vector2(0.3, 0.3), roughness: 0.95 });
  const skinM = std({ map: TEX.skin, color: 0xd8bfa4, roughness: 0.8 });
  const pantsM = std({ map: TEX.cloth, color: 0x3c3f45, roughness: 1 });
  const darkM = std({ color: 0x23211e, roughness: 0.7 });
  const gunMetal = std({ map: TEX.rust, color: 0x6a7076, roughness: 0.5, metalness: 0.8 });
  const gunWood = std({ map: TEX.wood, color: 0x9a7a54, roughness: 0.8 });
  const g = new THREE.Group();
  const torso = new THREE.Mesh(new THREE.BoxGeometry(0.54, 0.68, 0.32), jacket);
  torso.position.y = 1.26; torso.castShadow = true; g.add(torso);
  const hips = new THREE.Mesh(new THREE.BoxGeometry(0.46, 0.24, 0.3), pantsM);
  hips.position.y = 0.92; g.add(hips);
  const head = new THREE.Mesh(new THREE.SphereGeometry(0.19, 12, 10), skinM);
  head.scale.set(1, 1.15, 1); head.position.y = 1.8; head.castShadow = true; g.add(head);
  const capTop = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.21, 0.1, 12), jacket);
  capTop.position.y = 1.94; g.add(capTop);
  const brim = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.03, 0.16), jacket);
  brim.position.set(0, 1.9, 0.22); g.add(brim);
  const pack = new THREE.Mesh(new THREE.BoxGeometry(0.42, 0.52, 0.2), std({ map: TEX.cloth, color: 0x6b6248, roughness: 1 }));
  pack.position.set(0, 1.3, -0.27); pack.castShadow = true; g.add(pack);
  function limb(mat, x, y, wdt, len) {
    const pivot = new THREE.Group();
    pivot.position.set(x, y, 0);
    const geo = new THREE.BoxGeometry(wdt, len, wdt);
    geo.translate(0, -len / 2, 0);
    const m = new THREE.Mesh(geo, mat);
    m.castShadow = true;
    pivot.add(m);
    g.add(pivot);
    return pivot;
  }
  const armL = limb(jacket, -0.34, 1.52, 0.15, 0.62);
  const armR = limb(jacket, 0.34, 1.52, 0.15, 0.62);
  const legL = limb(pantsM, -0.16, 0.92, 0.19, 0.85);
  const legR = limb(pantsM, 0.16, 0.92, 0.19, 0.85);
  [legL, legR].forEach(leg => {
    const boot = new THREE.Mesh(new THREE.BoxGeometry(0.2, 0.12, 0.3), darkM);
    boot.position.set(0, -0.85, 0.05);
    leg.add(boot);
  });
  armL.rotation.x = -1.15;
  armR.rotation.x = -1.3;
  const sg = new THREE.Group();
  const recv = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.12, 0.42), gunMetal);
  sg.add(recv);
  const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.55, 8), gunMetal);
  barrel.rotation.x = Math.PI / 2; barrel.position.set(0.02, 0.04, 0.5); sg.add(barrel);
  const pump2 = new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.08, 0.2), gunWood);
  pump2.position.set(0.02, -0.02, 0.42); sg.add(pump2);
  const stock2 = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.14, 0.3), gunWood);
  stock2.position.set(0.02, -0.04, -0.3); stock2.rotation.x = 0.3; sg.add(stock2);
  sg.position.set(0.18, 1.42, 0.3);
  g.add(sg);
  const pistol = new THREE.Group();
  const slide2 = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.09, 0.32), gunMetal);
  slide2.position.set(0, 0, 0.08); pistol.add(slide2);
  const grip2 = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.18, 0.1), gunWood);
  grip2.position.set(0, -0.11, -0.06); grip2.rotation.x = 0.35; pistol.add(grip2);
  pistol.position.set(0.18, 1.42, 0.32);
  g.add(pistol);
  playerMuzzleRef = new THREE.Object3D();
  playerMuzzleRef.position.set(0.2, 1.46, 1.08);
  g.add(playerMuzzleRef);
  scene.add(g);
  playerMeshParts = { group: g, armL, armR, legL, legR, sg, pistol };
}
function muzzleWorldPos() {
  const ref = (viewMode === '25d' && playerMuzzleRef) ? playerMuzzleRef : (weaponName === 'shotgun' ? muzzleRefShot : muzzleRefPistol);
  const v = V3();
  ref.getWorldPosition(v);
  return v;
}

/* ================= player ================= */
const player = {
  pos: V3(98, 0, 104),
  vel: V3(),
  yaw: -1.0, pitch: 0,
  hp: 100, maxHp: 100,
  stamina: 100, exhausted: false,
  grounded: true, crouching: false, lastGroundAt: 0, coyote: 0.12,
  eye: 1.62, bobPh: 0, bobY: 0, stepAcc: 0,
  lastHurt: -99, shake: 0, dead: false
};
const PLAYER_R = 0.38;
let viewMode = '25d'; // '25d' = oblique follow cam, 'fps' = first person
const camSm = V3(98, 14, 118);
let jumpQueued = false;
let triggerHeld = false;

function resetPlayer() {
  player.pos.set(98, 0, 104);
  player.vel.set(0, 0, 0);
  player.yaw = -1.0; player.pitch = 0;
  player.hp = player.maxHp;
  player.stamina = 100; player.exhausted = false;
  player.grounded = true; player.crouching = false; player.lastGroundAt = 0;
  player.eye = 1.62; player.bobPh = 0; player.bobY = 0; player.stepAcc = 0;
  player.lastHurt = -99; player.shake = 0; player.dead = false;
  document.body.classList.remove('lowhp');
}

/* ================= zombies ================= */
const ZDEF = {
  shambler: { r: 0.36, speed: 2.1, hp: 100, dmg: 12, score: 100, atkCd: 1.15, scale: 1.0, cloth: 0x55604a, skin: 0x9aa583, turn: 2.6 },
  runner: { r: 0.34, speed: 4.9, hp: 70, dmg: 10, score: 150, atkCd: 0.85, scale: 0.96, cloth: 0x6d5540, skin: 0xc2a284, turn: 4.2 },
  brute: { r: 0.58, speed: 2.9, hp: 350, dmg: 24, score: 400, atkCd: 1.35, scale: 1.42, cloth: 0x4c4638, skin: 0x8b8d76, turn: 1.7 }
};
const GEO = {
  torso: new THREE.BoxGeometry(0.58, 0.72, 0.34),
  head: new THREE.SphereGeometry(0.21, 12, 10),
  arm: (() => { const g2 = new THREE.BoxGeometry(0.16, 0.64, 0.16); g2.translate(0, -0.28, 0); return g2; })(),
  leg: (() => { const g2 = new THREE.BoxGeometry(0.2, 0.85, 0.2); g2.translate(0, -0.4, 0); return g2; })(),
  eye: new THREE.SphereGeometry(0.032, 6, 6)
};
GEO.head.scale(1, 1.15, 1);
let clothTexShared = TEX.cloth; // woven fabric under cloth colours (swapped to uploaded Fabric032 when it loads)
function makeZombieMesh(type) {
  const def = ZDEF[type];
  const s = def.scale;
  const clothMat = std({ map: clothTexShared, color: def.cloth, roughness: 0.95, emissive: 0x141210, emissiveIntensity: 0.35, envMapIntensity: 0.3 });
  const skinMat = std({ map: TEX.skin, color: def.skin, normalMap: TEX_N.skin, normalScale: new THREE.Vector2(0.35, 0.35), roughnessMap: TEX_R.skin, roughness: 1, emissive: 0x201208, emissiveIntensity: 0.5, envMapIntensity: 0.3 });
  const pantsMat = std({ map: TEX.cloth, color: 0x59554e, roughness: 1, envMapIntensity: 0.25 });
  const eyeMat = std({ color: 0x1a0505, emissive: type === 'shambler' ? 0xffc46a : 0xff3524, emissiveIntensity: 2.2 });
  const group = new THREE.Group();
  const body = new THREE.Group();
  group.add(body);

  const torso = new THREE.Mesh(GEO.torso, clothMat);
  torso.position.y = 1.28;
  if (type === 'brute') torso.scale.set(1.4, 1.05, 1.3);
  torso.castShadow = true;
  body.add(torso);

  const head = new THREE.Mesh(GEO.head, skinMat);
  head.position.set(0, 1.82, 0.03);
  head.castShadow = true;
  body.add(head);
  [-0.085, 0.085].forEach(ex => {
    const eye = new THREE.Mesh(GEO.eye, eyeMat);
    eye.position.set(ex, 1.86, 0.21);
    body.add(eye);
  });
  if (type === 'runner') body.rotation.x = 0.18;

  function limb(geo, mat, x, y, z, thick) {
    const pivot = new THREE.Group();
    pivot.position.set(x, y, z);
    const m = new THREE.Mesh(geo, mat);
    m.castShadow = true;
    if (thick) m.scale.set(thick, 1, thick);
    pivot.add(m);
    body.add(pivot);
    return pivot;
  }
  const armL = limb(GEO.arm, clothMat, -0.38, 1.55, 0, type === 'brute' ? 1.5 : 1);
  const armR = limb(GEO.arm, clothMat, 0.38, 1.55, 0, type === 'brute' ? 1.5 : 1);
  const legL = limb(GEO.leg, pantsMat, -0.17, 0.95, 0, type === 'brute' ? 1.3 : 1);
  const legR = limb(GEO.leg, pantsMat, 0.17, 0.95, 0, type === 'brute' ? 1.3 : 1);

  const hit = new THREE.Mesh(new THREE.CylinderGeometry(def.r + 0.06, def.r + 0.06, 1.85, 8), MAT.invisible);
  hit.position.y = 0.95;
  group.add(hit);

  group.scale.setScalar(s);
  return { group, body, armL, armR, legL, legR, hit, mats: [clothMat, skinMat, pantsMat] };
}

const zombies = [];
const SPAWN_POINTS = [
  [36, 34], [120, 8], [8, 90], [205, 38], [232, 90],
  [33, 133], [204, 144], [120, 172], [156, 124], [176, 28], [14, 150]
];
function spawnZombie(type) {
  const def = ZDEF[type];
  const hpScale = Math.min(1 + 0.13 * (wave - 1), 2.2);
  const spScale = Math.min(1 + 0.025 * wave, 1.35);
  let bx = SPAWN_POINTS[0][0], bz = SPAWN_POINTS[0][1], bestScore = 1e9;
  for (let i = 0; i < 14; i++) {
    const p = SPAWN_POINTS[randi(0, SPAWN_POINTS.length - 1)];
    const d = Math.hypot(p[0] - player.pos.x, p[1] - player.pos.z);
    const score = d < 26 ? 1000 - d : Math.abs(d - 46);
    if (score < bestScore) { bestScore = score; bx = p[0]; bz = p[1]; }
    if (d >= 30 && d <= 62) break;
  }
  const parts = makeZombieMesh(type);
  const x = bx + rand(-3, 3), sz = bz + rand(-3, 3);
  parts.group.position.set(x, -1.7 * def.scale, sz);
  const yaw = Math.atan2(player.pos.x - x, player.pos.z - sz);
  parts.group.rotation.y = yaw;
  scene.add(parts.group);
  const z = {
    type, def, scale: def.scale,
    group: parts.group, body: parts.body,
    armL: parts.armL, armR: parts.armR, legL: parts.legL, legR: parts.legR,
    hitMesh: parts.hit, mats: parts.mats,
    pos: parts.group.position,
    vel: V3(), face: yaw,
    hp: def.hp * hpScale, maxHp: def.hp * hpScale,
    speed: def.speed * spScale * rand(0.9, 1.1),
    state: 'wander', mem: V3(x, 0, sz), alertT: 0,
    wanderT: 0, tx: x, tz: sz,
    atkCd: rand(0.3, 0.9), atkPh: 0, staggerT: 0, hitFlash: 0,
    riseT: 1, dead: false, deadT: 0, ph: rand(0, TAU),
    groanT: rand(2, 7), senseT: rand(0, 0.15), canSee: false, stuckT: 0, detourT: 0, detourSide: 1,
    fallAxis: Math.random() < 0.5 ? 1 : -1, fallRoll: rand(-0.4, 0.4)
  };
  parts.hit.userData.zref = z;
  zombies.push(z);
  burst(V3(x, 0.3, sz), 0x4a3a28, 10, 2.2, 0.6, 0.09, 9);
  return z;
}
function removeZombie(z) {
  scene.remove(z.group);
  z.mats.forEach(m => m.dispose());
  z.hitMesh.geometry.dispose();
}
function hearNoise(x, zPos, radius) {
  for (const z of zombies) {
    if (z.dead || z.riseT > 0.4) continue;
    if (Math.hypot(x - z.pos.x, zPos - z.pos.z) < radius) {
      z.mem.set(x, 0, zPos);
      z.alertT = Math.max(z.alertT, 4);
      if (z.state === 'wander') z.state = 'investigate';
    }
  }
}
function damageZombie(z, dmg, point, dir, crit) {
  if (z.dead || z.riseT > 0.55) return;
  z.hp -= dmg;
  z.hitFlash = 0.14;
  z.staggerT = Math.max(z.staggerT, z.type === 'brute' ? 0.14 : 0.32);
  const kb = (crit ? 5.5 : 3) * (z.type === 'brute' ? 0.4 : 1);
  z.vel.addScaledVector(dir, kb);
  burst(point, 0x7d1214, crit ? 12 : 6, 3.2, 0.5, 0.055, 7);
  burst(point, 0x4d0a0c, 4, 1.6, 0.6, 0.04, 5);
  if (z.hp <= 0) {
    z.dead = true; z.deadT = 0;
    kills++;
    const pts = z.def.score + (crit ? 50 : 0);
    score += pts;
    popup('+' + pts, crit ? 'crit' : '');
    if (crit) popup('HEADSHOT!', 'crit');
    spawnDecal(z.pos.x, z.pos.z, rand(1.1, 1.6) * z.scale, false);
    const roll = Math.random();
    if (z.type === 'brute') {
      addPickup('health', z.pos.x + 1.2, z.pos.z);
      addPickup('shells', z.pos.x - 1.2, z.pos.z + 0.6);
    } else if (roll < 0.08) addPickup('health', z.pos.x, z.pos.z);
    else if (roll < 0.24) addPickup('shells', z.pos.x, z.pos.z);
    else if (roll < 0.34) addPickup('pistol', z.pos.x, z.pos.z);
    SFX.hit(true); SFX.flesh();
    showHitmarker(true);
  } else {
    SFX.hit(crit); SFX.flesh();
    showHitmarker(crit);
    if (crit && Math.random() < 0.5) spawnDecal(z.pos.x + rand(-0.3, 0.3), z.pos.z + rand(-0.3, 0.3), 0.55, false);
  }
  updateHUD();
}
function damagePlayer(amount, fromX, fromZ) {
  if (state !== 'playing' || player.dead || hurtCd > 0) return;
  hurtCd = 0.3;
  player.hp -= amount;
  player.lastHurt = elapsed;
  player.shake = Math.min(1, player.shake + 0.45);
  dmgFlashVal = 0.85;
  const dx = player.pos.x - fromX, dz = player.pos.z - fromZ;
  const d = Math.hypot(dx, dz) || 1;
  player.vel.x += dx / d * 3.2;
  player.vel.z += dz / d * 3.2;
  SFX.hurt();
  if (player.hp <= 0) {
    player.hp = 0;
    player.dead = true;
    gameOver();
  }
  updateHUD();
}

/* ================= pickups ================= */
const pickups = [];
function makePickupMesh(kind) {
  const g = new THREE.Group();
  const glowColor = kind === 'health' ? 0xff7a6a : 0xffd98a;
  const smat = new THREE.SpriteMaterial({ map: TEX.glow, color: glowColor, transparent: true, opacity: 0.55, depthWrite: false });
  const spr = new THREE.Sprite(smat);
  spr.scale.set(2.2, 2.2, 1);
  spr.position.y = 1.0;
  g.add(spr);
  const boxMat = kind === 'health'
    ? std({ color: 0xe8e6df, roughness: 0.5 })
    : std({ map: TEX.wood, color: 0x51663c, roughness: 0.85 });
  const box = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.34, 0.44), boxMat);
  box.position.y = 0.95;
  box.castShadow = true;
  g.add(box);
  const inner = new THREE.Group();
  inner.position.y = 0.95;
  if (kind === 'health') {
    const cm = std({ color: 0xc22725, emissive: 0x5a0d0a, emissiveIntensity: 0.6 });
    const v = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.4, 0.03), cm);
    v.position.z = 0.235; inner.add(v);
    const hz = new THREE.Mesh(new THREE.BoxGeometry(0.4, 0.14, 0.03), cm);
    hz.position.z = 0.235; inner.add(hz);
    const lid = new THREE.Mesh(new THREE.BoxGeometry(0.66, 0.08, 0.48), std({ color: 0xf2f0e8, roughness: 0.45 }));
    lid.position.y = 0.2; inner.add(lid);
    const band = new THREE.Mesh(new THREE.BoxGeometry(0.64, 0.06, 0.46), cm);
    band.position.y = 0.12; inner.add(band);
  } else {
    const shellMat = std({ color: 0xb02a22, roughness: 0.4, metalness: 0.3 });
    const brassMat = std({ color: 0xc9a24a, roughness: 0.35, metalness: 0.85 });
    const n = kind === 'shells' ? 6 : 5;
    for (let i = 0; i < n; i++) {
      const shg = new THREE.Group();
      const sbody = new THREE.Mesh(new THREE.CylinderGeometry(0.033, 0.033, 0.13, 8), kind === 'shells' ? shellMat : brassMat);
      sbody.position.y = 0.02;
      const sbase = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.045, 8), kind === 'shells' ? brassMat : shellMat);
      sbase.position.y = -0.06;
      shg.add(sbody); shg.add(sbase);
      shg.position.set(-0.18 + (i % 3) * 0.18, 0.24, -0.08 + Math.floor(i / 3) * 0.16);
      inner.add(shg);
    }
  }
  g.add(inner);
  const labelTex = labelTexture(kind === 'health' ? '+ HEALTH' : (kind === 'shells' ? 'SHELLS' : '+ AMMO'), kind === 'health' ? '#ff9d94' : '#ffd98a');
  const lmat = new THREE.SpriteMaterial({ map: labelTex, transparent: true, depthWrite: false });
  const label = new THREE.Sprite(lmat);
  label.scale.set(1.9, 0.48, 1);
  label.position.y = 1.85;
  g.add(label);
  g.userData.inner = inner;
  return g;
}
function addPickup(kind, x, z) {
  const mesh = makePickupMesh(kind);
  mesh.position.set(x, 0, z);
  scene.add(mesh);
  pickups.push({ kind, x, z, mesh, ph: rand(0, TAU), life: 50 });
}
function clearPickups() {
  pickups.forEach(p => {
    scene.remove(p.mesh);
    p.mesh.traverse(o => {
      if (o.material && o.material.map && o.isSprite) o.material.map.dispose();
    });
  });
  pickups.length = 0;
}

/* ================= barrels (runtime state) ================= */
const barrels = [];
function resetBarrels() {
  barrels.forEach(b => {
    b.exploded = false; b.fuse = 0;
    b.body.visible = true;
    b.group.visible = true;
    b.bodyMat.color.set(b.kind === 'fuel' ? 0xb04034 : 0xffffff);
  });
}
function explodeBarrel(b) {
  if (b.exploded) return;
  b.exploded = true; b.fuse = 0;
  b.body.visible = false;
  b.group.visible = false;
  const pos = V3(b.x, 0.6, b.z);
  burst(pos, 0xff9a3c, 26, 9, 0.7, 0.16, 6);
  burst(pos, 0xffcf6a, 14, 6, 0.5, 0.12, 4);
  burst(pos, 0x555049, 16, 4, 1.2, 0.3, -1.5); // smoke rises (negative gravity via vel)
  particles.forEach(p => { if (p.mesh.position.distanceTo(pos) < 3) p.grav = -1 + Math.random(); });
  spawnDecal(b.x, b.z, rand(2.2, 3), true);
  transientLight.position.set(b.x, 1.6, b.z);
  transientLight.intensity = 3.2;
  SFX.explosion();
  hearNoise(b.x, b.z, 70);
  const pd = Math.hypot(player.pos.x - b.x, player.pos.z - b.z);
  player.shake = Math.min(1, player.shake + clamp(0.7 - pd * 0.012, 0.12, 0.7));
  for (const z of zombies) {
    if (z.dead) continue;
    const d = Math.hypot(z.pos.x - b.x, z.pos.z - b.z);
    if (d < 17) {
      const f = 1 - d / 17;
      const dir = V3(z.pos.x - b.x, 0.3, z.pos.z - b.z).normalize();
      z.vel.addScaledVector(dir, 4 + f * 9);
      damageZombie(z, lerp(150, 25, d / 17), V3(z.pos.x, 1.1, z.pos.z), dir, false);
    }
  }
  if (pd < 15) {
    const dir = V3(player.pos.x - b.x, 0, player.pos.z - b.z).normalize();
    player.vel.addScaledVector(dir, (1 - pd / 15) * 8);
    player.vel.y += (1 - pd / 15) * 4;
    damagePlayer(lerp(42, 6, pd / 15), b.x, b.z);
  }
  barrels.forEach(o => {
    if (o !== b && !o.exploded && o.kind === 'fuel' && Math.hypot(o.x - b.x, o.z - b.z) < 19 && o.fuse <= 0) {
      o.fuse = rand(0.15, 0.4);
    }
  });
  updateHUD();
}

/* ================= game state ================= */
let state = 'loading'; // loading | menu | playing | paused | over
let wave = 1, score = 0, kills = 0;
let queue = [], spawnTimer = 0, interT = 0;
let waveTotal = 0, waveSpawned = 0;
let hurtCd = 0, dmgFlashVal = 0, elapsed = 0, groanGlobalT = 0;
let started = false;

function startWave(n) {
  wave = n;
  const total = Math.min(6 + n * 3, 42);
  const brutes = n >= 4 ? Math.floor((n - 1) / 2) : 0;
  const runners = Math.round(total * Math.min(0.1 + n * 0.03, 0.35));
  queue = [];
  for (let i = 0; i < brutes; i++) queue.push('brute');
  for (let i = 0; i < runners; i++) queue.push('runner');
  while (queue.length < total) queue.push('shambler');
  queue.sort(() => Math.random() - 0.5);
  waveTotal = total; waveSpawned = 0;
  spawnTimer = 0.8;
  interT = 0;
  showBanner('WAVE ' + n, total + ' DEAD RISING');
  SFX.sting();
  updateHUD();
}
function resetGame(start) {
  for (const z of zombies) removeZombie(z);
  zombies.length = 0;
  clearPickups();
  clearParticles();
  clearDecals();
  tracers.forEach(tr => scene.remove(tr.line));
  tracers.length = 0;
  resetBarrels();
  resetPlayer();
  weaponName = 'shotgun';
  mags = { shotgun: 6, pistol: 12 };
  reserves = { shotgun: 30, pistol: 60 };
  fireCd = 0; reloadT = 0; switchT = 0; muzzleT = 0; recoil = 0;
  triggerHeld = false;
  flashOn = true; crouchOn = false;
  $('btnLight').classList.add('on');
  $('btnCrouch').classList.remove('on');
  score = 0; kills = 0; wave = 1; queue = []; interT = 0; waveTotal = 0; waveSpawned = 0;
  hurtCd = 0; dmgFlashVal = 0;
  addPickup('health', 60, 75);
  addPickup('shells', 72, 77);
  addPickup('health', 120, 56);
  addPickup('pistol', 156, 124);
  addPickup('shells', 205, 52);
  addPickup('health', 110, 80);
  if (start) startWave(1);
  updateHUD();
}
function startGame() {
  ensureAudio();
  resetGame(true);
  started = true;
  state = 'playing';
  $('loadingScreen').classList.add('hidden');
  $('pauseScreen').classList.add('hidden');
  $('endScreen').classList.add('hidden');
  if (!isTouch) lockPointer();
}
function pauseGame() {
  if (state !== 'playing') return;
  state = 'paused';
  triggerHeld = false;
  if (document.pointerLockElement) document.exitPointerLock();
  $('pauseScreen').classList.remove('hidden');
}
function resumeGame() {
  if (state !== 'paused') return;
  state = 'playing';
  $('pauseScreen').classList.add('hidden');
  if (!isTouch) lockPointer();
}
function gameOver() {
  state = 'over';
  triggerHeld = false;
  if (document.pointerLockElement) document.exitPointerLock();
  $('endStats').innerHTML =
    'Score <b>' + score + '</b><br>Wave reached <b>' + wave + '</b><br>Zombies killed <b>' + kills + '</b>';
  $('endScreen').classList.remove('hidden');
  playTone(220, 1.1, 0.4, 'sawtooth', 52);
}
function lockPointer() {
  try {
    const p = renderer.domElement.requestPointerLock();
    if (p && p.catch) p.catch(() => {});
  } catch (e) {}
}
document.addEventListener('pointerlockchange', () => {
  if (!document.pointerLockElement && state === 'playing' && started && !isTouch) {
    // Esc pressed → the browser exits lock; show pause.
    state = 'paused';
    triggerHeld = false;
    $('pauseScreen').classList.remove('hidden');
  }
});

/* ================= HUD ================= */
const hpFill = $('hpFill'), stFill = $('stFill'), hpText = $('hpText');
const waveText = $('waveText'), zombText = $('zombText'), scoreText = $('scoreText');
const weaponText = $('weaponText'), ammoText = $('ammoText'), reloadNote = $('reloadNote');
let _hudCache = {};
function setText(el, key, val) {
  if (_hudCache[key] !== val) { _hudCache[key] = val; el.textContent = val; }
}
function updateHUD() {
  const hp = Math.ceil(player.hp);
  hpFill.style.width = clamp(player.hp / player.maxHp * 100, 0, 100) + '%';
  stFill.style.width = clamp(player.stamina, 0, 100) + '%';
  setText(hpText, 'hp', String(hp));
  document.body.classList.toggle('lowhp', player.hp > 0 && player.hp < 30);
  setText(waveText, 'wave', String(wave));
  const alive = zombies.reduce((n, z) => n + (z.dead ? 0 : 1), 0);
  setText(zombText, 'zleft', (alive + queue.length) + ' LEFT');
  setText(scoreText, 'score', String(score));
  const w = WEAPONS[weaponName];
  setText(weaponText, 'wep', w.name);
  const mag = mags[weaponName], res = reserves[weaponName];
  setText(ammoText, 'ammo', mag + ' / ' + res);
  ammoText.classList.toggle('low', mag === 0 || (mag <= 2 && res === 0));
  let note = '';
  if (reloadT > 0) note = 'RELOADING…';
  else if (mag === 0 && res > 0) note = 'PRESS RELOAD';
  else if (mag === 0 && res === 0) note = 'NO AMMO — FIND LOOT!';
  else if (interT > 0) note = 'NEXT WAVE ' + Math.ceil(interT) + 's';
  setText(reloadNote, 'note', note);
}
function showBanner(title, sub) {
  const b = $('banner');
  $('bannerTitle').textContent = title;
  $('bannerSub').textContent = sub || '';
  b.classList.remove('show');
  void b.offsetWidth;
  b.classList.add('show');
}
function showHitmarker(crit) {
  if (window.CrosshairUI) { window.CrosshairUI.hit(crit); return; }
  const h = $('hitmarker');
  h.className = crit ? 'crit' : '';
  h.style.opacity = '1';
  clearTimeout(showHitmarker._t);
  showHitmarker._t = setTimeout(() => { h.style.opacity = '0'; }, crit ? 240 : 150);
}
function popup(text, cls) {
  const box = $('popups');
  while (box.children.length >= 5) box.removeChild(box.firstChild);
  const d = document.createElement('div');
  d.className = 'popup' + (cls ? ' ' + cls : '');
  d.textContent = text;
  box.appendChild(d);
  setTimeout(() => { if (d.parentNode) d.parentNode.removeChild(d); }, 980);
}

/* minimap + compass */
const mm = $('minimap').getContext('2d');
const mmCanvas = $('minimap');
mmCanvas.width = 264; mmCanvas.height = 198;
mmCanvas.style.height = (mmCanvas.clientWidth * 0.75) + 'px';
function drawMinimap() {
  const W = 264, H = 198, sx = W / WORLD_W, sz = H / WORLD_D;
  mm.fillStyle = '#0b100c';
  mm.fillRect(0, 0, W, H);
  // roads
  mm.fillStyle = '#3a3f47';
  mm.fillRect(0, 84 * sz, W, 12 * sz);
  mm.fillRect(114 * sx, 0, 12 * sx, H);
  // pond + quarry
  mm.fillStyle = '#17405c';
  mm.beginPath(); mm.ellipse(33 * sx, 133 * sz, 25 * sx, 15 * sz, 0, 0, TAU); mm.fill();
  mm.fillStyle = '#4c4842';
  mm.beginPath(); mm.ellipse(204 * sx, 144 * sz, 22 * sx, 15 * sz, 0, 0, TAU); mm.fill();
  // buildings
  mm.fillStyle = '#6f6657';
  BUILDINGS.forEach(bd => {
    mm.fillRect((bd[0] - bd[2] / 2) * sx, (bd[1] - bd[3] / 2) * sz, bd[2] * sx, bd[3] * sz);
  });
  // zombies
  for (const z of zombies) {
    if (z.dead) continue;
    mm.fillStyle = z.type === 'brute' ? '#ff3524' : '#ff7a5c';
    mm.beginPath();
    mm.arc(z.pos.x * sx, z.pos.z * sz, z.type === 'brute' ? 5 : 3, 0, TAU);
    mm.fill();
  }
  // pickups
  mm.fillStyle = '#ffd98a';
  pickups.forEach(p => { mm.beginPath(); mm.arc(p.x * sx, p.z * sz, 2.6, 0, TAU); mm.fill(); });
  // safehouse marker
  mm.strokeStyle = '#8ed65f'; mm.lineWidth = 2;
  mm.strokeRect((64.5 - 12.5) * sx, (59 - 9) * sz, 25 * sx, 18 * sz);
  // player arrow
  mm.save();
  mm.translate(player.pos.x * sx, player.pos.z * sz);
  mm.rotate(-player.yaw); // canvas: north-up; yaw 0 faces -Z(up)
  mm.fillStyle = '#ffffff';
  mm.beginPath();
  mm.moveTo(0, -6); mm.lineTo(4.2, 5); mm.lineTo(-4.2, 5);
  mm.closePath(); mm.fill();
  mm.restore();
}
const cm = $('compass').getContext('2d');
function drawCompass() {
  const W = 560, H = 60, cx = W / 2;
  cm.clearRect(0, 0, W, H);
  cm.fillStyle = 'rgba(0,0,0,0)';
  cm.fillRect(0, 0, W, H);
  let heading = (-player.yaw * 180 / Math.PI) % 360;
  if (heading < 0) heading += 360;
  const pxPerDeg = W / 150;
  cm.font = '800 30px system-ui, Arial';
  cm.textAlign = 'center'; cm.textBaseline = 'middle';
  const names = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };
  for (let deg = 0; deg < 360; deg += 15) {
    let rel = deg - heading;
    if (rel > 180) rel -= 360;
    if (rel < -180) rel += 360;
    if (Math.abs(rel) > 75) continue;
    const x = cx + rel * pxPerDeg;
    if (names[deg]) {
      cm.fillStyle = deg === 0 ? '#ff8a75' : '#e8e2d0';
      cm.fillText(names[deg], x, 28);
    } else {
      cm.fillStyle = 'rgba(232,226,208,0.55)';
      cm.fillRect(x - 1.5, 22, 3, 12);
    }
  }
  // safehouse tick
  const sdx = 64.5 - player.pos.x, sdz = 59 - player.pos.z;
  let sHeading = (Math.atan2(sdx, -sdz) * 180 / Math.PI + 360) % 360;
  let sRel = sHeading - heading;
  if (sRel > 180) sRel -= 360;
  if (sRel < -180) sRel += 360;
  if (Math.abs(sRel) <= 75) {
    const x = cx + sRel * pxPerDeg;
    cm.fillStyle = '#8ed65f';
    cm.beginPath(); cm.arc(x, 48, 7, 0, TAU); cm.fill();
  }
  // centre marker
  cm.fillStyle = '#ffd98a';
  cm.beginPath();
  cm.moveTo(cx - 8, 6); cm.lineTo(cx + 8, 6); cm.lineTo(cx, 16);
  cm.closePath(); cm.fill();
}

/* ================= shooting ================= */
const raycaster = new THREE.Raycaster();
raycaster.far = 320;
const tracers = [];
const _fwd = V3(), _right = V3(), _up = V3(), _org = V3(), _dir = V3(), _tmp = V3();
const _tracerDir = V3(), _tracerUp = V3(0, 1, 0), _tracerQ = new THREE.Quaternion();
function addTracer(a, b) {
  const len = a.distanceTo(b);
  if (len < 0.5) return;
  const geo = new THREE.CylinderGeometry(0.014, 0.014, len, 5, 1, true);
  geo.translate(0, len / 2, 0);
  const mat = new THREE.MeshBasicMaterial({ color: 0xffc46a, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false });
  const m = new THREE.Mesh(geo, mat);
  _tracerDir.subVectors(b, a).normalize();
  _tracerQ.setFromUnitVectors(_tracerUp, _tracerDir);
  m.quaternion.copy(_tracerQ);
  m.position.copy(a);
  scene.add(m);
  tracers.push({ line: m, life: 0.09 });
}
function updateTracers(dt) {
  for (let i = tracers.length - 1; i >= 0; i--) {
    const tr = tracers[i];
    tr.life -= dt;
    tr.line.material.opacity = clamp(tr.life / 0.09, 0, 1) * 0.9;
    if (tr.life <= 0) {
      scene.remove(tr.line);
      tr.line.geometry.dispose();
      tr.line.material.dispose();
      tracers.splice(i, 1);
    }
  }
}

function startReload() {
  const w = WEAPONS[weaponName];
  if (state !== 'playing' || reloadT > 0 || reserves[weaponName] <= 0 || mags[weaponName] >= w.mag) return;
  reloadT = w.reload; reloadDur = w.reload;
  if (weaponName === 'shotgun') SFX.reloadShotgun(); else SFX.reloadPistol();
  updateHUD();
}
function switchWeapon(to) {
  const next = to || (weaponName === 'shotgun' ? 'pistol' : 'shotgun');
  if (state !== 'playing' || next === weaponName || switchT > 0) return;
  weaponName = next;
  reloadT = 0;
  switchT = 0.32;
  fireCd = Math.max(fireCd, 0.28);
  SFX.switchW();
  updateHUD();
}
function toggleViewMode() {
  viewMode = viewMode === '25d' ? 'fps' : '25d';
  const b = $('btnCam');
  if (b) { b.textContent = viewMode === '25d' ? '2.5D' : '3D'; b.classList.toggle('on', viewMode === 'fps'); }
  if (viewMode === '25d') {
    const fhx = -Math.sin(player.yaw), fhz = -Math.cos(player.yaw);
    camSm.set(player.pos.x - fhx * 15, player.pos.y + 11.5, player.pos.z - fhz * 15);
  }
  if (window.CrosshairUI) window.CrosshairUI.kick(2);
}
if ($('btnCam')) $('btnCam').addEventListener('click', () => toggleViewMode());
function toggleFlash() {
  flashOn = !flashOn;
  flashlight.visible = flashOn;
  $('btnLight').classList.toggle('on', flashOn);
  playTone(flashOn ? 880 : 620, 0.05, 0.14, 'square');
}
function fireWeapon() {
  const w = WEAPONS[weaponName];
  if (state !== 'playing' || player.dead) return;
  if (reloadT > 0 || switchT > 0 || fireCd > 0) return;
  if (mags[weaponName] <= 0) {
    SFX.dry();
    fireCd = 0.3;
    startReload();
    return;
  }
  mags[weaponName]--;
  fireCd = w.rate;
  muzzleT = 0.055;
  recoil = Math.min(0.16, recoil + w.kick);
  if (window.CrosshairUI) window.CrosshairUI.kick(weaponName === 'shotgun' ? 16 : 7);
  player.pitch = clamp(player.pitch + w.kick * 0.14, -1.45, 1.45);
  player.yaw += rand(-0.004, 0.004) * (weaponName === 'shotgun' ? 2 : 1);
  player.shake = Math.min(1, player.shake + (weaponName === 'shotgun' ? 0.22 : 0.08));
  if (weaponName === 'shotgun') SFX.shotgun(); else SFX.pistol();
  hearNoise(player.pos.x, player.pos.z, w.noise);
  // eject brass
  if (viewMode === '25d') {
    _org.set(player.pos.x, player.pos.y + player.eye, player.pos.z);
    const cp2 = Math.cos(player.pitch);
    _fwd.set(-Math.sin(player.yaw) * cp2, Math.sin(player.pitch), -Math.cos(player.yaw) * cp2).normalize();
    _right.set(Math.cos(player.yaw), 0, -Math.sin(player.yaw));
    _up.crossVectors(_right, _fwd);
  } else {
    camera.getWorldPosition(_org);
    camera.getWorldDirection(_fwd);
    _right.setFromMatrixColumn(camera.matrixWorld, 0);
    _up.setFromMatrixColumn(camera.matrixWorld, 1);
  }
  const muzzle = muzzleWorldPos();
  burst(_tmp.copy(_org).addScaledVector(_right, 0.3).addScaledVector(_up, -0.18), 0xd8a83c, weaponName === 'shotgun' ? 5 : 2, 1.2, 0.45, 0.025, 9); // shell ejection

  const envList = shootEnv;
  const zList = [];
  for (const z of zombies) if (!z.dead && z.riseT < 0.6) zList.push(z.hitMesh);

  for (let pellet = 0; pellet < w.pellets; pellet++) {
    let ox = (Math.random() + Math.random() - 1) * w.spread;
    let oy = (Math.random() + Math.random() - 1) * w.spread;
    if (window.ShotgunSpread) {
      const sp = window.ShotgunSpread.effective(w.spread, { sprinting: player.sprinting, moving: Math.hypot(player.vel.x, player.vel.z) > 0.5, recoil: recoil });
      const oo = window.ShotgunSpread.offset(sp);
      ox = oo[0]; oy = oo[1];
    }
    _dir.copy(_fwd).addScaledVector(_right, ox).addScaledVector(_up, oy).normalize();
    raycaster.set(_org, _dir);
    raycaster.far = w.range + 60;
    const hits = raycaster.intersectObjects(envList.concat(zList), false);
    const hit = hits.length ? hits[0] : null;
    let endPoint = null;
    let applied = false;

    if (!hit || hit.object.userData.env !== true && !hit.object.userData.zref) {
      // might be a miss or env hit — check aim assist
    }
    if (hit && hit.object.userData.zref) {
      const z = hit.object.userData.zref;
      const crit = hit.point.y > z.pos.y + 1.38 * z.scale;
      endPoint = hit.point;
      const fall = clamp(1 - hit.distance / (w.range * 1.6), 0.35, 1);
      damageZombie(z, w.damage * fall * (crit ? 3 : 1), hit.point, _dir, crit);
      applied = true;
    } else {
      // mobile aim-assist: snap to a zombie near the crosshair if LOS is clear
      let best = null, bestAng = 0.14;
      for (const z of zombies) {
        if (z.dead || z.riseT > 0.5) continue;
        _tmp.set(z.pos.x, z.pos.y + 1.1 * z.scale, z.pos.z).sub(_org);
        const d = _tmp.length();
        if (d > w.range) continue;
        const ang = _dir.angleTo(_tmp.normalize());
        if (ang < bestAng && !segmentBlocked(_org, z.pos)) { bestAng = ang; best = z; }
      }
      if (best) {
        endPoint = V3(best.pos.x, best.pos.y + 1.1 * best.scale, best.pos.z);
        const fall = clamp(1 - endPoint.distanceTo(_org) / (w.range * 1.6), 0.35, 1);
        damageZombie(best, w.damage * fall, endPoint, _dir, false);
        applied = true;
      }
    }
    if (!applied) {
      if (hit) {
        endPoint = hit.point;
        burst(hit.point, 0xcfc8a8, 3, 2, 0.3, 0.03, 6);
      } else {
        endPoint = _org.clone().addScaledVector(_dir, 110);
      }
      // barrel hit check (ray passed near a barrel centre)
      if (hit && hit.object.parent) {
        const b = barrels.find(bb => bb.group === hit.object.parent || bb.body === hit.object);
        if (b && !b.exploded && b.kind === 'fuel') explodeBarrel(b);
      }
    }
    if (endPoint) addTracer(muzzle.clone(), endPoint.clone ? endPoint.clone() : endPoint);
  }
  if (mags[weaponName] === 0) startReload();
  updateHUD();
}

/* ================= input ================= */
const keys = new Set();
window.addEventListener('keydown', e => {
  if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(e.code)) e.preventDefault();
  keys.add(e.code);
  if (state !== 'playing') return;
  if (e.code === 'KeyR') startReload();
  if (e.code === 'KeyF') toggleFlash();
  if (e.code === 'KeyQ') switchWeapon();
  if (e.code === 'Digit1') switchWeapon('shotgun');
  if (e.code === 'Digit2') switchWeapon('pistol');
  if (e.code === 'Space') jumpQueued = true;
  if (e.code === 'KeyV') toggleViewMode();
  if (e.code === 'Escape') pauseGame();
});
window.addEventListener('keyup', e => keys.delete(e.code));
window.addEventListener('blur', () => { keys.clear(); triggerHeld = false; });

document.addEventListener('mousemove', e => {
  if (state !== 'playing' || !document.pointerLockElement) return;
  player.yaw -= e.movementX * 0.0022;
  player.pitch = clamp(player.pitch - e.movementY * 0.0022, -1.45, 1.45);
});
renderer.domElement.addEventListener('mousedown', e => {
  if (state !== 'playing') return;
  if (!isTouch && !document.pointerLockElement) { lockPointer(); return; }
  if (e.button === 0) triggerHeld = true;
});
window.addEventListener('mouseup', () => { if (!fireHeld) triggerHeld = false; });
document.addEventListener('contextmenu', e => e.preventDefault());

/* touch: left joystick to move, drag right side to look */
let fireHeld = false;
const joy = { id: null, ox: 0, oy: 0, dx: 0, dy: 0, mag: 0 };
const look = { id: null, lx: 0, ly: 0 };
function joyShow() {
  const b = $('joyLBase'), n = $('joyLNub');
  b.style.display = 'block'; n.style.display = 'block';
  b.style.left = joy.ox + 'px'; b.style.top = joy.oy + 'px';
  n.style.left = (joy.ox + joy.dx * 38) + 'px';
  n.style.top = (joy.oy + joy.dy * 38) + 'px';
}
function joyHide() {
  $('joyLBase').style.display = 'none';
  $('joyLNub').style.display = 'none';
}
function joySet(touch) {
  let dx = (touch.clientX - joy.ox) / 56, dy = (touch.clientY - joy.oy) / 56;
  const m = Math.hypot(dx, dy);
  if (m > 1) { dx /= m; dy /= m; }
  joy.dx = dx; joy.dy = dy; joy.mag = Math.min(1, m);
  joyShow();
}
document.addEventListener('touchstart', e => {
  if (state !== 'playing') return;
  if (e.target.closest('button') || e.target.closest('.overlay')) return;
  e.preventDefault();
  for (const tc of e.changedTouches) {
    if (tc.clientX < window.innerWidth * 0.45 && joy.id === null) {
      joy.id = tc.identifier; joy.ox = tc.clientX; joy.oy = tc.clientY;
      joySet(tc);
    } else if (look.id === null) {
      look.id = tc.identifier; look.lx = tc.clientX; look.ly = tc.clientY;
    }
  }
}, { passive: false });
document.addEventListener('touchmove', e => {
  if (state !== 'playing') return;
  e.preventDefault();
  for (const tc of e.changedTouches) {
    if (tc.identifier === joy.id) joySet(tc);
    else if (tc.identifier === look.id) {
      const dx = tc.clientX - look.lx, dy = tc.clientY - look.ly;
      look.lx = tc.clientX; look.ly = tc.clientY;
      player.yaw -= dx * 0.0046;
      player.pitch = clamp(player.pitch - dy * 0.0046, -1.45, 1.45);
    }
  }
}, { passive: false });
function touchDone(e) {
  for (const tc of e.changedTouches) {
    if (tc.identifier === joy.id) { joy.id = null; joy.dx = joy.dy = joy.mag = 0; joyHide(); }
    if (tc.identifier === look.id) look.id = null;
  }
}
document.addEventListener('touchend', touchDone);
document.addEventListener('touchcancel', touchDone);

function holdButton(el, on, off) {
  el.addEventListener('pointerdown', e => { e.preventDefault(); on(); });
  const end = e => { if (off) off(); };
  el.addEventListener('pointerup', end);
  el.addEventListener('pointerleave', end);
  el.addEventListener('pointercancel', end);
}
holdButton($('btnFire'), () => { fireHeld = true; triggerHeld = true; }, () => { fireHeld = false; triggerHeld = false; });
holdButton($('btnJump'), () => { jumpQueued = true; });
$('btnReload').addEventListener('pointerdown', e => { e.preventDefault(); startReload(); });
$('btnGun').addEventListener('pointerdown', e => { e.preventDefault(); switchWeapon(); });
$('btnLight').addEventListener('pointerdown', e => { e.preventDefault(); toggleFlash(); });
$('btnCrouch').addEventListener('pointerdown', e => {
  e.preventDefault();
  crouchOn = !crouchOn;
  e.currentTarget.classList.toggle('on', crouchOn);
});
$('btnPause').addEventListener('click', () => {
  if (state === 'playing') pauseGame();
  else if (state === 'paused') resumeGame();
});
$('btnPlay').addEventListener('click', startGame);
$('btnResume').addEventListener('click', resumeGame);
$('btnRestartP').addEventListener('click', startGame);
$('btnRestartE').addEventListener('click', startGame);

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
  const mmEl = $('minimap');
  mmEl.style.height = (mmEl.clientWidth * 0.75) + 'px';
});

/* ================= per-frame updates ================= */
function updatePlayer(dt) {
  // wish direction
  let ix = 0, iz = 0; // iz: -1 forward handled below via keys mapping
  let fwdIn = 0, strafeIn = 0;
  if (keys.has('KeyW') || keys.has('ArrowUp')) fwdIn += 1;
  if (keys.has('KeyS') || keys.has('ArrowDown')) fwdIn -= 1;
  if (keys.has('KeyA') || keys.has('ArrowLeft')) strafeIn -= 1;
  if (keys.has('KeyD') || keys.has('ArrowRight')) strafeIn += 1;
  if (joy.id !== null) { fwdIn = -joy.dy; strafeIn = joy.dx; }
  let mag = Math.hypot(fwdIn, strafeIn);
  if (mag > 1) { fwdIn /= mag; strafeIn /= mag; mag = 1; }
  const moving = mag > 0.08;

  const crouching = crouchOn || keys.has('ControlLeft') || keys.has('ControlRight') || keys.has('KeyC');
  player.crouching = crouching;
  const wantSprint = (keys.has('ShiftLeft') || keys.has('ShiftRight') || (joy.id !== null && joy.mag > 0.93))
    && moving && !crouching && !player.exhausted && player.stamina > 1;
  player.sprinting = wantSprint;
  if (wantSprint) {
    player.stamina -= 17 * dt;
    if (player.stamina <= 0) { player.stamina = 0; player.exhausted = true; }
  } else {
    player.stamina = Math.min(100, player.stamina + 13 * dt);
    if (player.exhausted && player.stamina > 25) player.exhausted = false;
  }
  let speed = 4.4;
  if (crouching) speed *= 0.52;
  else if (wantSprint) speed *= 1.42;

  const sin = Math.sin(player.yaw), cos = Math.cos(player.yaw);
  // forward = (-sin, -cos), right = (cos, -sin)
  const wx = (-sin * fwdIn + cos * strafeIn) * speed * mag;
  const wz = (-cos * fwdIn - sin * strafeIn) * speed * mag;
  const accel = player.grounded ? 11 : 2.2;
  const f = 1 - Math.exp(-accel * dt);
  player.vel.x = lerp(player.vel.x, wx, f);
  player.vel.z = lerp(player.vel.z, wz, f);

  // gravity / jump (120 ms coyote time so edges feel fair)
  player.vel.y -= 20 * dt;
  if (player.grounded) player.lastGroundAt = elapsed;
  if (jumpQueued) {
    jumpQueued = false;
    const coyoteOk = window.Capsule ? window.Capsule.coyoteOk(player.lastGroundAt, elapsed, player.coyote) : (elapsed - player.lastGroundAt) <= 0.12;
    if ((player.grounded || coyoteOk) && !crouching) {
      player.vel.y = 6.4;
      player.grounded = false;
      player.lastGroundAt = -99;
      SFX.jump();
    }
  }
  const prevVy = player.vel.y;
  player.pos.y += player.vel.y * dt;
  player.pos.x += player.vel.x * dt;
  player.pos.z += player.vel.z * dt;
  if (player.pos.y <= 0) {
    if (!player.grounded && prevVy < -7) {
      SFX.land();
      hearNoise(player.pos.x, player.pos.z, 9);
      burst(V3(player.pos.x, 0.15, player.pos.z), 0x6a5f45, 6, 1.4, 0.4, 0.06, 5);
    }
    player.pos.y = 0;
    player.vel.y = 0;
    player.grounded = true;
    player.lastGroundAt = elapsed;
  }
  collideCircle(player.pos, PLAYER_R);

  // head bob + footsteps + noise
  const hSpeed = Math.hypot(player.vel.x, player.vel.z);
  if (player.grounded && hSpeed > 0.4) {
    player.bobPh += dt * hSpeed * 1.9;
    player.bobY = Math.sin(player.bobPh) * (player.sprinting ? 0.05 : 0.03);
    player.stepAcc += hSpeed * dt;
    const stride = crouching ? 3.0 : (player.sprinting ? 2.3 : 2.0);
    if (player.stepAcc > stride) {
      player.stepAcc = 0;
      SFX.step(player.sprinting, crouching, ((player.pos.z > 82 && player.pos.z < 98) || (player.pos.x > 114 && player.pos.x < 126)) ? 255 : 430);
      hearNoise(player.pos.x, player.pos.z, crouching ? 4 : (player.sprinting ? 15 : 8));
    }
  } else {
    player.bobY = lerp(player.bobY, 0, 1 - Math.exp(-8 * dt));
  }
  // crouch eye height
  const targetEye = crouching ? 0.98 : 1.62;
  player.eye = window.Capsule ? window.Capsule.approach(player.eye, targetEye, dt, 10) : lerp(player.eye, targetEye, 1 - Math.exp(-10 * dt));

  // sprint FOV kick
  const targetFov = viewMode === '25d' ? ((player.sprinting && hSpeed > 4) ? 62 : 55) : ((player.sprinting && hSpeed > 4) ? 82 : 75);
  if (Math.abs(camera.fov - targetFov) > 0.1) {
    camera.fov = lerp(camera.fov, targetFov, 1 - Math.exp(-6 * dt));
    camera.updateProjectionMatrix();
  }

  // regen to 40hp after 7s safe
  if (player.hp > 0 && player.hp < 40 && elapsed - player.lastHurt > 7) {
    player.hp = Math.min(40, player.hp + 5 * dt);
  }

  // camera transform: 2.5D follow cam (default) or first-person
  player.shake = Math.max(0, player.shake - dt * 2.2);
  const sh = player.shake * 0.035;
  const lean = -strafeIn * 0.012;
  if (viewMode === '25d') {
    const fhx = -Math.sin(player.yaw), fhz = -Math.cos(player.yaw);
    const desX = player.pos.x - fhx * 15 + rand(-sh, sh) * 6;
    const desY = player.pos.y + 11.5 + rand(-sh, sh) * 4;
    const desZ = player.pos.z - fhz * 15 + rand(-sh, sh) * 6;
    const cf = 1 - Math.exp(-6 * dt);
    camSm.x += (desX - camSm.x) * cf;
    camSm.y += (desY - camSm.y) * cf;
    camSm.z += (desZ - camSm.z) * cf;
    camera.position.copy(camSm);
    camera.lookAt(player.pos.x + fhx * 5, player.pos.y + 1.2 + player.pitch * 2.5 + rand(-sh, sh) * 3, player.pos.z + fhz * 5);
    camera.rotation.z += lean + rand(-sh, sh) * 0.3;
  } else {
    camera.position.set(
      player.pos.x + rand(-sh, sh),
      player.pos.y + player.eye + player.bobY + rand(-sh, sh) * 0.6,
      player.pos.z
    );
    camera.rotation.set(
      player.pitch + rand(-sh, sh) * 0.5,
      player.yaw,
      lean + rand(-sh, sh) * 0.3
    );
  }
  // survivor character (2.5D only): walk-cycle legs, gun-forward arms, recoil kick
  if (playerMeshParts) {
    const pm = playerMeshParts;
    pm.group.visible = viewMode === '25d';
    if (pm.group.visible) {
      pm.group.position.set(player.pos.x, player.pos.y + player.bobY * 0.7, player.pos.z);
      pm.group.rotation.y = player.yaw + Math.PI;
      const sw2 = Math.sin(player.bobPh) * (hSpeed > 0.4 ? 0.55 : 0.08);
      pm.legL.rotation.x = sw2;
      pm.legR.rotation.x = -sw2;
      pm.armL.rotation.x = -1.15 + Math.sin(player.bobPh) * 0.05 - recoil * 0.4;
      pm.armR.rotation.x = -1.3 - recoil * 0.5;
      pm.sg.visible = weaponName === 'shotgun';
      pm.pistol.visible = weaponName === 'pistol';
      pm.sg.position.z = 0.3 - recoil * 0.35;
      pm.pistol.position.z = 0.32 - recoil * 0.35;
      pm.group.scale.y = crouching ? 0.78 : 1;
    }
  }

  // viewmodel animation
  recoil = Math.max(0, recoil - dt * 0.55);
  const bobX = Math.sin(player.bobPh * 0.5) * 0.008 * (hSpeed > 0.4 ? 1 : 0);
  const bobYv = Math.abs(Math.sin(player.bobPh)) * 0.012 * (hSpeed > 0.4 ? 1 : 0);
  const portraitVm = camera.aspect < 0.9;
  const vmX = portraitVm ? 0.17 : 0.27;
  const vmY = portraitVm ? -0.31 : -0.24;
  const vmZ = portraitVm ? -0.62 : -0.5;
  vmGroup.scale.setScalar(portraitVm ? 0.58 : 0.78);
  vmGroup.position.set(vmX + bobX, vmY - bobYv - (crouching ? 0.03 : 0), vmZ + recoil * 0.55);
  let vmRotX = recoil * 1.1;
  if (reloadT > 0) {
    const p = 1 - reloadT / reloadDur;
    vmRotX += Math.sin(p * Math.PI) * -0.75;
    vmGroup.position.y -= Math.sin(p * Math.PI) * 0.07;
  }
  if (switchT > 0) {
    const p = 1 - switchT / 0.32;
    vmGroup.position.y -= (1 - p) * 0.22;
    vmRotX += (1 - p) * 0.5;
  }
  vmGroup.rotation.x = vmRotX;
  vmShotgun.visible = weaponName === 'shotgun';
  vmPistol.visible = weaponName === 'pistol';

  // muzzle flash
  if (muzzleT > 0) {
    muzzleT -= dt;
    const mp = muzzleWorldPos();
    muzzleFlashMesh.position.copy(mp);
    muzzleFlashMesh.visible = true;
    const sc = weaponName === 'shotgun' ? rand(0.5, 0.75) : rand(0.35, 0.5);
    muzzleFlashMesh.scale.set(sc, sc, 1);
    muzzleFlashMesh.material.rotation = rand(0, TAU);
    // one pooled point light, refreshed only when dim: short-lived + throttled
    if (transientLight.intensity < 1.2) {
      transientLight.position.copy(mp);
      transientLight.intensity = 1.6;
    }
  } else {
    muzzleFlashMesh.visible = false;
  }

  if (triggerHeld) fireWeapon();
}

function updateZombies(dt) {
  groanGlobalT -= dt;
  let nearestGroan = null, nearestGD = 1e9;
  for (const z of zombies) {
    const def = z.def;
    if (z.dead) {
      z.deadT += dt;
      const fallF = clamp(z.deadT * 2.2, 0, 1);
      z.body.rotation.x = z.fallAxis * fallF * 1.45 * 0.5 + fallF * 1.45 * 0.5;
      z.body.rotation.x = fallF * 1.45 * z.fallAxis;
      z.body.rotation.z = fallF * z.fallRoll;
      if (z.deadT > 4) z.pos.y -= dt * 0.35;
      continue;
    }
    z.hitFlash = Math.max(0, z.hitFlash - dt);
    z.staggerT = Math.max(0, z.staggerT - dt);
    z.atkCd = Math.max(0, z.atkCd - dt);
    z.atkPh = Math.max(0, z.atkPh - dt * 2.6);
    const flashI = z.hitFlash > 0 ? 0.85 : 0;
    z.mats.forEach(m => { if ('emissive' in m) m.emissive.setRGB(flashI, flashI * 0.15, flashI * 0.12); });

    if (z.riseT > 0) {
      z.riseT = Math.max(0, z.riseT - dt / 1.15);
      z.pos.y = -1.7 * z.scale * z.riseT;
      if (Math.random() < dt * 8) burst(V3(z.pos.x + rand(-0.3, 0.3), 0.15, z.pos.z + rand(-0.3, 0.3)), 0x4a3a28, 2, 1.2, 0.5, 0.06, 7);
      continue;
    }
    z.pos.y = 0;

    // senses (staggered)
    z.senseT -= dt;
    if (z.senseT <= 0) {
      z.senseT = 0.15;
      const dx = player.pos.x - z.pos.x, dz = player.pos.z - z.pos.z;
      const dp = Math.hypot(dx, dz);
      let sight = z.type === 'runner' ? 34 : 28;
      if (flashOn) {
        const angTo = Math.atan2(-(z.pos.x - player.pos.x), -(z.pos.z - player.pos.z));
        sight = Math.abs(angDiff(player.yaw, angTo)) < 0.5 ? 48 : 24;
      }
      const toPlayer = Math.atan2(dx, dz);
      const facing = Math.abs(angDiff(z.face, toPlayer)) < 1.25;
      z.canSee = dp < sight && (dp < 7 || facing)
        && !segmentBlocked(z.pos, player.pos);
      if (z.canSee) {
        z.state = 'chase';
        z.mem.set(player.pos.x, 0, player.pos.z);
        z.alertT = 5;
      }
    }
    if (!z.canSee && z.alertT > 0) {
      z.alertT -= dt;
      z.state = 'investigate';
      if (z.alertT <= 0) z.state = 'wander';
    } else if (!z.canSee && z.state === 'chase') {
      z.state = 'investigate';
    }

    let tx, tz, spd;
    if (z.state === 'chase') { tx = player.pos.x; tz = player.pos.z; spd = z.speed; }
    else if (z.state === 'investigate') {
      tx = z.mem.x; tz = z.mem.z; spd = z.speed * 0.72;
      if (Math.hypot(z.pos.x - tx, z.pos.z - tz) < 1.2) { z.alertT = 0; z.state = 'wander'; }
    } else {
      z.state = 'wander';
      z.wanderT -= dt;
      if (z.wanderT <= 0 || Math.hypot(z.pos.x - z.tx, z.pos.z - z.tz) < 1) {
        z.wanderT = rand(2, 5);
        z.tx = clamp(z.pos.x + rand(-24, 24), 3, WORLD_W - 3);
        z.tz = clamp(z.pos.z + rand(-24, 24), 3, WORLD_D - 3);
      }
      tx = z.tx; tz = z.tz; spd = z.speed * 0.34;
    }
    if (z.staggerT > 0) spd *= 0.15;
    let want = Math.atan2(tx - z.pos.x, tz - z.pos.z);
    z.detourT = Math.max(0, (z.detourT || 0) - dt);
    if (z.detourT > 0) want += (z.detourSide || 1) * 1.35;
    z.face = turnToward(z.face, want, def.turn * dt);
    const movingSpd = spd;
    const px0 = z.pos.x, pz0 = z.pos.z;
    z.pos.x += Math.sin(z.face) * movingSpd * dt;
    z.pos.z += Math.cos(z.face) * movingSpd * dt;
    // knockback
    z.pos.x += z.vel.x * dt;
    z.pos.z += z.vel.z * dt;
    z.vel.multiplyScalar(Math.max(0, 1 - 5 * dt));
    collideCircle(z.pos, def.r);
    // stuck against a building? steer around it instead of pushing forever
    if (z.staggerT <= 0 && spd > 0.5 && z.state !== 'wander') {
      const moved = Math.hypot(z.pos.x - px0, z.pos.z - pz0);
      if (moved < spd * dt * 0.35) {
        z.stuckT = (z.stuckT || 0) + dt;
        if (z.stuckT > 1.1) {
          z.stuckT = 0;
          z.detourT = 1.3;
          z.detourSide = Math.random() < 0.5 ? -1 : 1;
        }
      } else z.stuckT = 0;
    }
    z.group.rotation.y = z.face;
    z.ph += dt * (2 + movingSpd * 1.6);

    // animation (LOD: beyond ~42 m limbs update at half rate — same rig, less CPU)
    const lodD = Math.hypot(player.pos.x - z.pos.x, player.pos.z - z.pos.z);
    z.lodT = (z.lodT || 0) + dt;
    if (lodD <= 42 || z.lodT >= 0.033) {
      z.lodT = 0;
      const sw = Math.sin(z.ph) * 0.55;
      z.legL.rotation.x = sw * (z.state === 'wander' ? 0.6 : 1);
      z.legR.rotation.x = -sw * (z.state === 'wander' ? 0.6 : 1);
      const baseArm = z.type === 'runner' ? -0.55 : -1.15;
      z.armL.rotation.x = baseArm + Math.sin(z.ph) * 0.18 - z.atkPh * 0.45;
      z.armR.rotation.x = baseArm - Math.sin(z.ph) * 0.18 - z.atkPh * 0.45;
      z.armL.rotation.z = 0.15 + Math.sin(z.ph * 0.7) * 0.08;
      z.armR.rotation.z = -0.15 - Math.cos(z.ph * 0.7) * 0.08;
      z.body.rotation.x = (z.type === 'runner' ? 0.18 : 0) + z.atkPh * 0.3 + Math.sin(z.ph * 0.5) * 0.04;
      z.body.rotation.z = Math.sin(z.ph * 0.8) * 0.05;
    }

    // attack
    const dp2 = Math.hypot(player.pos.x - z.pos.x, player.pos.z - z.pos.z);
    if (dp2 < def.r + PLAYER_R + 0.55 && z.atkCd <= 0 && !player.dead) {
      z.atkCd = def.atkCd;
      z.atkPh = 1;
      damagePlayer(def.dmg, z.pos.x, z.pos.z);
    }

    z.groanT -= dt;
    if (z.groanT <= 0) {
      z.groanT = rand(3, 8);
      const d = Math.hypot(player.pos.x - z.pos.x, player.pos.z - z.pos.z);
      if (d < nearestGD) { nearestGD = d; nearestGroan = z; }
    }
  }
  if (nearestGroan && groanGlobalT <= 0 && nearestGD < 26) {
    groanGlobalT = 0.55;
    const dxg = nearestGroan.pos.x - player.pos.x, dzg = nearestGroan.pos.z - player.pos.z;
    const rightComp = dxg * Math.cos(player.yaw) - dzg * Math.sin(player.yaw);
    const fwdComp = -dxg * Math.sin(player.yaw) - dzg * Math.cos(player.yaw);
    const pan = clamp(rightComp / Math.max(1, Math.hypot(rightComp, fwdComp)), -0.85, 0.85);
    SFX.groan(clamp(0.3 - nearestGD * 0.009, 0.05, 0.28), pan);
  }
  // separation
  for (let i = 0; i < zombies.length; i++) {
    const a = zombies[i];
    if (a.dead) continue;
    for (let j = i + 1; j < zombies.length; j++) {
      const b = zombies[j];
      if (b.dead) continue;
      const dx = b.pos.x - a.pos.x, dz = b.pos.z - a.pos.z;
      const d = Math.hypot(dx, dz), min = a.def.r + b.def.r + 0.15;
      if (d > 0.001 && d < min) {
        const push = (min - d) / 2;
        a.pos.x -= dx / d * push; a.pos.z -= dz / d * push;
        b.pos.x += dx / d * push; b.pos.z += dz / d * push;
      }
    }
  }
  for (let i = zombies.length - 1; i >= 0; i--) {
    if (zombies[i].dead && zombies[i].deadT > 6) {
      removeZombie(zombies[i]);
      zombies.splice(i, 1);
    }
  }
}

function updateGameplay(dt) {
  // weapons timers
  fireCd = Math.max(0, fireCd - dt);
  switchT = Math.max(0, switchT - dt);
  hurtCd = Math.max(0, hurtCd - dt);
  if (reloadT > 0) {
    reloadT -= dt;
    if (reloadT <= 0) {
      const w = WEAPONS[weaponName];
      const need = w.mag - mags[weaponName];
      const take = Math.min(need, reserves[weaponName]);
      mags[weaponName] += take;
      reserves[weaponName] -= take;
      playTone(690, 0.06, 0.2, 'square');
      updateHUD();
    }
  }

  // waves
  const alive = zombies.reduce((n, z) => n + (z.dead ? 0 : 1), 0);
  const maxAlive = Math.min(6 + wave, 15);
  if (interT > 0) {
    interT -= dt;
    if (interT <= 0) startWave(wave + 1);
  } else if (queue.length > 0 && alive < maxAlive) {
    spawnTimer -= dt;
    if (spawnTimer <= 0) {
      try {
        spawnZombie(queue[queue.length - 1]);
        queue.pop();
        waveSpawned++;
      } catch (err) { console.error('zombie spawn failed', err); }
      spawnTimer = rand(0.65, 1.35);
    }
  } else if (queue.length === 0 && alive === 0 && started && waveTotal > 0 && waveSpawned >= waveTotal) {
    const bonus = 200 + wave * 50;
    score += bonus;
    showBanner('WAVE CLEARED', '+' + bonus + ' BONUS');
    SFX.clear();
    addPickup('shells', player.pos.x + 2.5, player.pos.z + 1.5);
    addPickup('health', player.pos.x - 2.5, player.pos.z + 2);
    addPickup('pistol', player.pos.x, player.pos.z - 3);
    interT = 6;
  }

  // barrels
  for (const b of barrels) {
    if (b.exploded) continue;
    if (b.fuse > 0) {
      b.fuse -= dt;
      if (b.fuse <= 0) explodeBarrel(b);
    } else if (b.kind === 'fire') {
      const d = Math.hypot(player.pos.x - b.x, player.pos.z - b.z);
      if (d < 26 && Math.random() < dt * 10) {
        burst(V3(b.x + rand(-0.15, 0.15), 1.05, b.z + rand(-0.15, 0.15)), Math.random() < 0.6 ? 0xff9a3c : 0xffd27a, 1, 0.4, 0.7, 0.05, -2.5);
      }
    }
  }

  // pickups
  for (let i = pickups.length - 1; i >= 0; i--) {
    const p = pickups[i];
    p.life -= dt;
    p.mesh.rotation.y += dt * 1.4;
    p.mesh.position.y = Math.sin(elapsed * 2.4 + p.ph) * 0.08;
    const blink = p.life < 5 ? (Math.sin(elapsed * 12) > 0 ? 1 : 0.3) : 1;
    p.mesh.traverse(o => { if (o.isSprite) o.material.opacity = o.material.opacity; });
    p.mesh.visible = blink > 0.5;
    if (p.life <= 0) {
      scene.remove(p.mesh);
      pickups.splice(i, 1);
      continue;
    }
    if (!player.dead && Math.hypot(player.pos.x - p.x, player.pos.z - p.z) < 1.5) {
      if (p.kind === 'health') {
        player.hp = Math.min(player.maxHp, player.hp + 45);
        popup('+45 HEALTH', 'good');
      } else if (p.kind === 'shells') {
        reserves.shotgun += 12;
        popup('+12 SHELLS', 'good');
      } else {
        reserves.pistol += 24;
        popup('+24 ROUNDS', 'good');
      }
      SFX.pickup();
      scene.remove(p.mesh);
      pickups.splice(i, 1);
      updateHUD();
    }
  }

  // ambient animation
  updateAmbientFx(dt);
}

function updateAmbientFx(dt) {
  const tt = elapsed;
  for (const f of flamesFx) {
    const fl = 1 + Math.sin(tt * 13 + f.ph) * 0.16 + Math.sin(tt * 29 + f.ph * 2) * 0.08;
    f.m1.scale.set(1 / fl, fl, 1);
    f.m2.scale.set(1, 1 / fl, 1);
    f.m2.rotation.z = Math.sin(tt * 7 + f.ph) * 0.12;
    f.spr.material.opacity = 0.28 + Math.sin(tt * 11 + f.ph) * 0.08;
  }
  for (const l of lampFx) {
    let v = 1;
    if (l.faulty) {
      const cyc = Math.floor(tt * 9 + l.ph);
      const hv = Math.abs(Math.sin(cyc * 12.9898) * 43758.5453) % 1;
      v = hv < 0.12 ? 0.15 : (hv < 0.24 ? 0.45 : 0.92 + Math.sin(tt * 31 + l.ph) * 0.08);
    }
    l.headMat.emissiveIntensity = 2.4 * v;
    l.smat.opacity = 0.3 * v;
    if (l.coneMat) l.coneMat.opacity = 0.032 * v;
  }
  transientLight.intensity *= Math.exp(-9 * dt);
  if (transientLight.intensity < 0.02) transientLight.intensity = 0;
  dmgFlashVal = Math.max(0, dmgFlashVal - dt * 1.5);
  $('damageFlash').style.opacity = String(dmgFlashVal * 0.9);
  // moon + light follow for shadow coverage
  moonLight.position.set(player.pos.x - 55, 95, player.pos.z - 75);
  moonLight.target.position.copy(player.pos);
  const skyDome = scene.getObjectByName('skyDome');
  if (skyDome) skyDome.position.copy(player.pos);
  const stars = scene.getObjectByName('stars');
  const moon = scene.getObjectByName('moon');
  if (stars) stars.position.copy(player.pos);
  if (stars && stars.geometry.attributes.color) {
    const colAttr = stars.geometry.attributes.color;
    const base = stars.userData.baseCols, ph = stars.userData.phase;
    for (let i = 0; i < ph.length; i++) {
      const tw = 0.55 + 0.45 * Math.sin(tt * (1.5 + (i % 5) * 0.35) + ph[i]) * Math.sin(tt * 0.7 + ph[i] * 2.3);
      colAttr.array[i * 3] = base[i * 3] * tw;
      colAttr.array[i * 3 + 1] = base[i * 3 + 1] * tw;
      colAttr.array[i * 3 + 2] = base[i * 3 + 2] * tw;
    }
    colAttr.needsUpdate = true;
  }
  const clouds = scene.getObjectByName('clouds');
  if (clouds) {
    clouds.position.set(player.pos.x, 0, player.pos.z);
    clouds.children.forEach((cs2, ci) => {
      cs2.position.x += dt * (1.2 + (ci % 4) * 0.5);
      if (cs2.position.x > 470) cs2.position.x = -470;
    });
  }
  if (moon) {
    moon.position.set(player.pos.x - 170, 165, player.pos.z - 260);
    moon.lookAt(camera.position);
    const mh = scene.getObjectByName('moonHalo');
    if (mh) mh.position.copy(moon.position);
  }
}

/* ================= main loop ================= */
let lastTs = performance.now();
const __fixedLoop = window.FixedLoop ? new window.FixedLoop(60, 4) : null;
function animate(ts) {
  requestAnimationFrame(animate);
  let frameDt = (ts - lastTs) / 1000;
  lastTs = ts;
  if (frameDt > 0.1) frameDt = 0.1;
  if (frameDt < 0) frameDt = 0;
  if (state === 'playing') {
    // simulation always advances in exact 1/60 s steps (clamped, no spiral)
    const stepOnce = (h) => {
      elapsed += h;
      updatePlayer(h);
      updateZombies(h);
      updateGameplay(h);
      updateParticles(h);
      updateTracers(h);
    };
    if (__fixedLoop) __fixedLoop.push(frameDt, stepOnce);
    else { let rem = frameDt; while (rem > 0) { const h = Math.min(rem, 1 / 60); stepOnce(h); rem -= h; } }
    drawMinimap();
    drawCompass();
    if (window.CrosshairUI) window.CrosshairUI.setMoveState(player.sprinting ? 1 : (Math.hypot(player.vel.x, player.vel.z) > 0.5 ? 0.45 : 0));
    if ((animate._hudT || 0) <= 0) { updateHUD(); animate._hudT = 0.12; }
    animate._hudT -= frameDt;
  } else if (state === 'paused' || state === 'over') {
    elapsed += frameDt;
    updateParticles(frameDt * 0.3);
  } else {
    // menu / loading backdrop: gentle camera sway at spawn
    elapsed += frameDt;
    updateAmbientFx(frameDt);
    updateParticles(frameDt);
    camera.position.set(player.pos.x + Math.sin(elapsed * 0.07) * 3, 2.2, player.pos.z + 6);
    camera.rotation.set(-0.06, player.yaw + Math.sin(elapsed * 0.11) * 0.3, 0);
    vmGroup.visible = false;
  }
  if (state === 'playing') vmGroup.visible = viewMode !== '25d';
  renderer.render(scene, camera);
}

/* ================= boot / loading ================= */
const TIPS = [
  'Tip: sprinting is loud — crouch to stay silent.',
  'Tip: headshots deal triple damage.',
  'Tip: red fuel barrels explode. Shoot them.',
  'Tip: your flashlight helps you see… and helps them see you.',
  'Tip: the safehouse (green on the map) restocks between waves.'
];
function setProgress(pct, msg) {
  $('loadBarFill').style.width = pct + '%';
  $('loadPct').textContent = pct + '%';
  if (msg) $('loadMsg').textContent = msg;
}
const nextFrame = () => new Promise(r => requestAnimationFrame(r));


function loadImage(src) {
  return new Promise((res, rej) => {
    const im = new Image();
    im.onload = () => res(im);
    im.onerror = rej;
    im.src = src;
  });
}
async function loadPhotoTextures() {
  const D = window.__PHOTO_DATA__ || {};
  async function photoTex(key, rx, ry) {
    if (!D[key]) return null;
    try {
      const img = await loadImage(D[key]);
      const S = Math.min(1024, Math.max(img.naturalWidth || 0, img.width || 0) || 1024);
      const c = document.createElement('canvas');
      c.width = c.height = S;
      c.getContext('2d').drawImage(img, 0, 0, S, S);
      const t = new THREE.CanvasTexture(c);
      t.wrapS = t.wrapT = THREE.RepeatWrapping;
      t.repeat.set(rx, ry);
      t.encoding = THREE.sRGBEncoding;
      t.anisotropy = MAX_ANISO;
      return t;
    } catch (e) { return null; }
  }
  // derive a 512px normal + roughness pair from a photo map (fast on phones)
  function derivedMaps(tex, strength, roughBase) {
    try {
      const S = 512;
      const c = document.createElement('canvas'); c.width = c.height = S;
      c.getContext('2d').drawImage(tex.image, 0, 0, S, S);
      const small = new THREE.CanvasTexture(c);
      small.wrapS = small.wrapT = THREE.RepeatWrapping;
      small.repeat.copy(tex.repeat); small.offset.copy(tex.offset);
      return { n: normalFromTex(small, strength), r: roughFromTex(small, roughBase) };
    } catch (e) { return null; }
  }
  const building = await photoTex('building', 2, 1);
  if (building) {
    TEX.brick = building;
    MAT.brick.map = building;
    MAT.brick.normalScale.set(0.45, 0.45);
    MAT.brick.color.set(0xd8c8ae);
    const dm = derivedMaps(building, 0.45, 150);
    if (dm) { MAT.brick.normalMap = dm.n; MAT.brick.roughnessMap = dm.r; }
    MAT.brick.needsUpdate = true;
  }
  const ground = await photoTex('ground', 44, 33);
  if (ground) {
    TEX.dirt = ground;
    const dm = derivedMaps(ground, 0.5, 165);
    if (dm) { TEX_N.dirt = dm.n; TEX_R.dirt = dm.r; }
  }
  const concrete = await photoTex('concrete', 2, 1);
  if (concrete) {
    TEX.concrete = concrete;
    MAT.concrete.map = concrete;
    MAT.concrete.color.set(0xbfbfbf);
    MAT.concrete.normalScale.set(0.4, 0.4);
    const dm = derivedMaps(concrete, 0.4, 170);
    if (dm) { MAT.concrete.normalMap = dm.n; MAT.concrete.roughnessMap = dm.r; }
    MAT.concrete.needsUpdate = true;
  }
  const wood = await photoTex('wood', 2, 1);
  if (wood) {
    TEX.wood = wood;
    MAT.wood.map = wood;
    MAT.barn.map = wood;
    const dm = derivedMaps(wood, 0.5, 180);
    if (dm) { MAT.wood.normalMap = dm.n; MAT.wood.roughnessMap = dm.r; MAT.barn.normalMap = dm.n; MAT.barn.roughnessMap = dm.r; }
    MAT.wood.needsUpdate = true;
    MAT.barn.needsUpdate = true;
  }
  const road = await photoTex('road', 1, 1);
  if (road) {
    TEX.asphalt = road;
    const dm = derivedMaps(road, 0.45, 180);
    if (dm) { TEX_N.asphalt = dm.n; TEX_R.asphalt = dm.r; }
  }
  const car = await photoTex('car', 1, 1);
  if (car) {
    TEX.carPaint = car;
    const dm = derivedMaps(car, 0.3, 60);
    if (dm) { TEX_N.carPaint = dm.n; TEX_R.carPaint = dm.r; }
  }
  const roof = await photoTex('roof', 3, 2);
  if (roof) {
    TEX.roof = roof;
    MAT.roof.map = roof;
    const dm = derivedMaps(roof, 0.55, 185);
    if (dm) { MAT.roof.normalMap = dm.n; MAT.roof.roughnessMap = dm.r; }
    MAT.roof.needsUpdate = true;
  }
  const stone = await photoTex('stone', 2, 1);
  if (stone) {
    TEX.stone = stone;
    MAT.stone.map = stone;
    const dm = derivedMaps(stone, 0.6, 185);
    if (dm) { MAT.stone.normalMap = dm.n; MAT.stone.roughnessMap = dm.r; }
    MAT.stone.needsUpdate = true;
  }
  const rust = await photoTex('rust', 1, 1);
  if (rust) {
    TEX.rust = rust;
    MAT.rust.map = rust;
    const dm = derivedMaps(rust, 0.55, 165);
    if (dm) { MAT.rust.normalMap = dm.n; MAT.rust.roughnessMap = dm.r; }
    MAT.rust.needsUpdate = true;
  }
  const bark = await photoTex('bark', 1, 1);
  if (bark) {
    TEX.bark = bark;
    MAT.bark.map = bark;
    const dm = derivedMaps(bark, 0.7, 215);
    if (dm) { MAT.bark.normalMap = dm.n; MAT.bark.roughnessMap = dm.r; }
    MAT.bark.needsUpdate = true;
  }
  const winLit = await photoTex('winLit', 1, 1);
  if (winLit) {
    TEX.windowLit = winLit;
    MAT.winLit.map = winLit;
    MAT.winLit.emissiveMap = winLit;
    MAT.winLit.emissiveIntensity = 0.95;
    MAT.winLit.needsUpdate = true;
  }
  const winDark = await photoTex('winDark', 1, 1);
  if (winDark) {
    TEX.windowDark = winDark;
    MAT.winDark.map = winDark;
    MAT.winDark.metalness = 0.55;
    MAT.winDark.roughness = 0.3;
    MAT.glassDark.map = winDark;
    MAT.glassDark.color.set(0x8a97a8);
    MAT.winDark.needsUpdate = true;
    MAT.glassDark.needsUpdate = true;
  }
  const gravel = await photoTex('gravel', 6, 6);
  if (gravel) TEX.gravel = gravel;
  const gravelDisp = await photoTex('gravelDisp', 6, 6);
  if (gravelDisp) TEX.gravelDisp = gravelDisp;
  const gravelRough = await photoTex('gravelRough', 6, 6);
  if (gravelRough) TEX.gravelRough = gravelRough;
  const gravelAO = await photoTex('gravelAO', 6, 6);
  if (gravelAO) TEX.gravelAO = gravelAO;
  const mossRough = await photoTex('mossRough', 3, 3);
  if (mossRough) TEX.mossRough = mossRough;
  const fabric = await photoTex('fabric', 1, 1);
  if (fabric) {
    TEX.fabric = fabric;
    TEX.cloth = fabric;
    clothTexShared = fabric;
    const sbTex = fabric.clone(); sbTex.repeat.set(2, 1); sbTex.needsUpdate = true;
    MAT.sandbag.map = sbTex;
    MAT.sandbag.needsUpdate = true;
  }
  const fire = await photoTex('fire', 1, 1);
  if (fire) { MAT.flame.map = fire; MAT.flame.needsUpdate = true; }
}
function makeEnvironment() {
  try {
    const c = document.createElement('canvas'); c.width = 1024; c.height = 512;
    const g = c.getContext('2d');
    const gr = g.createLinearGradient(0, 0, 0, 512);
    gr.addColorStop(0, '#0d1626');
    gr.addColorStop(0.48, '#26344e');
    gr.addColorStop(0.56, '#4a4034');
    gr.addColorStop(0.64, '#241f18');
    gr.addColorStop(1, '#14110d');
    g.fillStyle = gr; g.fillRect(0, 0, 1024, 512);
    const mg = g.createRadialGradient(300, 120, 4, 300, 120, 130);
    mg.addColorStop(0, 'rgba(232,240,255,0.95)');
    mg.addColorStop(0.18, 'rgba(190,205,240,0.5)');
    mg.addColorStop(1, 'rgba(190,205,240,0)');
    g.fillStyle = mg; g.fillRect(0, 0, 1024, 512);
    const wg = g.createRadialGradient(760, 300, 10, 760, 300, 360);
    wg.addColorStop(0, 'rgba(240,170,90,0.28)');
    wg.addColorStop(1, 'rgba(240,170,90,0)');
    g.fillStyle = wg; g.fillRect(0, 180, 1024, 332);
    for (let i = 0; i < 320; i++) {
      g.fillStyle = 'rgba(220,232,255,' + rand(0.25, 0.9) + ')';
      g.fillRect(Math.random() * 1024, Math.random() * 230, rand(1, 2.4), rand(1, 2.4));
    }
    const tex = new THREE.CanvasTexture(c);
    tex.mapping = THREE.EquirectangularReflectionMapping;
    tex.encoding = THREE.sRGBEncoding;
    const pmrem = new THREE.PMREMGenerator(renderer);
    pmrem.compileEquirectangularShader();
    scene.environment = pmrem.fromEquirectangular(tex).texture;
    tex.dispose();
    pmrem.dispose();
  } catch (e) { console.warn('environment failed', e); }
}

async function boot() {
  let tipIdx = 0;
  const tipTimer = setInterval(() => {
    tipIdx = (tipIdx + 1) % TIPS.length;
    $('loadTip').textContent = TIPS[tipIdx];
  }, 2600);

  setProgress(6, 'Painting textures\u2026');
  await nextFrame();
  setProgress(18, 'Pouring asphalt and dirt\u2026');
  await loadPhotoTextures();
  makeEnvironment();
  buildGround();
  await nextFrame();
  setProgress(38, 'Raising Ravenwood\u2026');
  buildBuildings();
  buildCars();
  await nextFrame();
  setProgress(58, 'Planting trees, wiring lamps\u2026');
  buildProps();
  await nextFrame();
  setProgress(74, 'Stacking barrels and crates\u2026');
  buildBarrels();
  initDecals();
  await nextFrame();
  setProgress(86, 'Loading weapons\u2026');
  buildViewmodels();
  buildPlayerMesh();
  await nextFrame();
  setProgress(94, 'Waking the hunter\u2026');
  resetGame(false);
  await nextFrame();
  scene.traverse(o => { if (o.isMesh && o.material && 'envMapIntensity' in o.material) o.material.envMapIntensity = 0.35; });
  setProgress(100, 'The dead are waiting.');
  clearInterval(tipTimer);
  const btn = $('btnPlay');
  btn.disabled = false;
  btn.textContent = '\u25B6 PLAY';
  state = 'menu';
}
requestAnimationFrame(animate);
boot();
})();
