const sharp = require('sharp');
const fs = require('fs');
const base = '/home/user/Terrain3D/project/zombie_hunter/textures/';
async function seamlessJpeg(file, size, q) {
  const orig = await sharp(base + file).resize(size, size, { fit: 'cover' }).png().toBuffer();
  const fh = await sharp(orig).flop().png().toBuffer();
  const fv = await sharp(orig).flip().png().toBuffer();
  const fhv = await sharp(orig).flop().flip().png().toBuffer();
  return sharp({ create: { width: size * 2, height: size * 2, channels: 4, background: '#000000' } })
    .composite([
      { input: orig, left: 0, top: 0 },
      { input: fh, left: size, top: 0 },
      { input: fv, left: 0, top: size },
      { input: fhv, left: size, top: size }
    ])
    .resize(size, size)
    .jpeg({ quality: q, mozjpeg: true })
    .toBuffer();
}
(async () => {
  const out = {};
  const plain = [['building','building_wall.png',1024,82],['road','road_asphalt.png',1024,82],['car','car_body.png',768,82],['fire','fire_flame.png',512,82],['winLit','window_lit_photo.jpg',768,80],['winDark','window_dark_photo.jpg',768,80],['fabric','fabric032_weave.jpg',768,82]];
  for (const [key, file, size, q] of plain) {
    const buf = await sharp(base + file).resize(size, size, { fit: 'cover' }).jpeg({ quality: q, mozjpeg: true }).toBuffer();
    out[key] = 'data:image/jpeg;base64,' + buf.toString('base64');
    console.log(key, buf.length);
  }
  const tiled = [['ground','ground_dirt.png',1024,85],['concrete','concrete_wall.png',1024,85],['wood','wood_planks.png',1024,85],['roof','roof_shingles.jpg',768,80],['stone','stone_wall.jpg',768,80],['rust','rust_metal.jpg',768,80],['bark','bark_photo.jpg',768,80],['gravel','gravel022_color.jpg',1024,85],['gravelDisp','gravel022_displacement.jpg',512,78],['gravelRough','gravel022_roughness.jpg',512,78],['gravelAO','gravel022_ao.jpg',512,78],['mossRough','moss004_roughness.jpg',512,78]];
  for (const [key, file, size, q] of tiled) {
    const buf = await seamlessJpeg(file, size, q);
    out[key] = 'data:image/jpeg;base64,' + buf.toString('base64');
    console.log(key + ' (seamless)', buf.length);
  }
  fs.writeFileSync('/tmp/photo_tex.json', JSON.stringify(out));
  console.log('total json bytes', fs.statSync('/tmp/photo_tex.json').size);
})();
