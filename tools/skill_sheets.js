#!/usr/bin/env node
/*
 * MYTHRAVEX skill sheet importer.
 *
 *   node tools/skill_sheets.js --import <file.png> --fighter kaelen --move special [--key green] [--columns 5]
 *   node tools/skill_sheets.js --table
 *
 * Animation strips are drawn on a flat chroma background. This tool keys the
 * background out, splits the strip at empty columns (so no limb or effect is
 * ever clipped), grounds every pose on a shared baseline, and repacks them
 * into equal, transparent cells. It updates <move>.png in the fighter's
 * Player 1 or Player 2 folder and rebuilds res://scripts/fighter_skill_data.gd.
 *
 * Unlike tools/fighter_sheets.js this keeps every detached effect (shockwaves,
 * blizzards, lightning branches): the whole slice of a pose travels together.
 *
 * Pass a separate source PNG to --import. Use --strip for an already aligned
 * strip and its optional matching VFX strip.
 */
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { FIGHTERS } = require('./fighter_sheets.js');

const ROOT = path.resolve(__dirname, '..');
const MANIFEST = path.join(__dirname, 'skill_manifest.json');
const PAD = 12;
const ALPHA_MIN = 10;

function skillFile(fighterId, move, suffix = '') {
  const fighter = FIGHTERS.find(entry => entry.id === fighterId);
  if (!fighter) throw new Error(`Unknown fighter: ${fighterId}`);
  if (move !== 'special' && move !== 'ultimate') throw new Error(`Unknown skill slot: ${move}`);
  return path.join(ROOT, fighter.dir, `${move}${suffix}.png`);
}

// ---------------------------------------------------------------------------
// PNG
// ---------------------------------------------------------------------------
function decodePng(file) {
  const b = fs.readFileSync(file);
  let off = 8, w = 0, h = 0, bitDepth = 0, colorType = 0, interlace = 0;
  const idat = [];
  while (off < b.length) {
    const len = b.readUInt32BE(off);
    const type = b.toString('ascii', off + 4, off + 8);
    const data = b.subarray(off + 8, off + 8 + len);
    if (type === 'IHDR') {
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      bitDepth = data[8]; colorType = data[9]; interlace = data[12];
    } else if (type === 'IDAT') idat.push(data);
    else if (type === 'IEND') break;
    off += 12 + len;
  }
  if (bitDepth !== 8 || colorType !== 6 || interlace !== 0) {
    throw new Error(`${file}: expected 8-bit RGBA non-interlaced PNG`);
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = w * 4;
  const px = Buffer.alloc(w * h * 4);
  let pos = 0;
  for (let y = 0; y < h; y++) {
    const filter = raw[pos++];
    const row = raw.subarray(pos, pos + stride);
    pos += stride;
    const o = y * stride, prev = o - stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= 4 ? px[o + x - 4] : 0;
      const up = y > 0 ? px[prev + x] : 0;
      const c = x >= 4 && y > 0 ? px[prev + x - 4] : 0;
      let v = row[x];
      if (filter === 1) v += a;
      else if (filter === 2) v += up;
      else if (filter === 3) v += (a + up) >> 1;
      else if (filter === 4) {
        const p = a + up - c, pa = Math.abs(p - a), pb = Math.abs(p - up), pc = Math.abs(p - c);
        v += pa <= pb && pa <= pc ? a : pb <= pc ? up : c;
      }
      px[o + x] = v & 255;
    }
  }
  return { w, h, px };
}

const CRC_TABLE = new Int32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const v of buf) c = CRC_TABLE[(c ^ v) & 255] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function pngChunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const typed = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(typed));
  return Buffer.concat([len, typed, crc]);
}
function encodePng(file, w, h, px) {
  const stride = w * 4;
  const raw = Buffer.alloc((stride + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (stride + 1)] = 0;
    px.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    pngChunk('IEND', Buffer.alloc(0)),
  ]));
}

// ---------------------------------------------------------------------------
// Chroma key
// ---------------------------------------------------------------------------
/** Removes a flat green / magenta background and despills the edges. */
function keyBackground(img, mode) {
  const { w, h, px } = img;
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    const r = px[o], g = px[o + 1], b = px[o + 2];
    if (px[o + 3] === 0) continue;
    const dominant = mode === 'magenta' ? Math.min(r, b) - g : g - Math.max(r, b);
    // The soft ground shadow is a dark, slightly green smear; keying only the
    // bright chroma would leave it behind as a grey blob under the feet.
    const darkGreen = mode !== 'magenta' && g > 24 && g - r > 10 && g - b > 8;
    if (dominant >= 24 || darkGreen) {
      px[o + 3] = 0;
    } else if (dominant > 8) {
      const keep = (dominant - 8) / 16;
      px[o + 3] = Math.round(px[o + 3] * keep);
      if (mode !== 'magenta') px[o + 1] = Math.max(r, b);
    }
    if (px[o + 3] > 0 && mode !== 'magenta' && px[o + 1] > Math.max(r, b) + 6) {
      px[o + 1] = Math.max(r, b) + 6;
    }
  }
  return img;
}

/** Drops the thin frame some generators leave around the strip. */
function trimBorders(img, n) {
  const w = img.w - n * 2, h = img.h - n * 2;
  const px = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) {
    img.px.copy(px, y * w * 4, ((y + n) * img.w + n) * 4, ((y + n) * img.w + n + w) * 4);
  }
  return { w, h, px };
}

// ---------------------------------------------------------------------------
// Components
// ---------------------------------------------------------------------------
function components(img) {
  const { w, h, px } = img;
  const labels = new Int32Array(w * h).fill(-1);
  const stack = new Int32Array(w * h);
  const list = [];
  for (let i = 0; i < w * h; i++) {
    if (labels[i] !== -1 || px[i * 4 + 3] <= ALPHA_MIN) continue;
    const id = list.length;
    let sp = 0;
    stack[sp++] = i;
    labels[i] = id;
    let minX = w, minY = h, maxX = -1, maxY = -1, area = 0;
    while (sp > 0) {
      const p = stack[--sp];
      const x = p % w, y = (p / w) | 0;
      area++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          const q = ny * w + nx;
          if (labels[q] !== -1 || px[q * 4 + 3] <= ALPHA_MIN) continue;
          labels[q] = id;
          stack[sp++] = q;
        }
      }
    }
    list.push({ id, x: minX, y: minY, w: maxX - minX + 1, h: maxY - minY + 1, area });
  }
  return { list, labels };
}

/** Dropping tiny JPEG specks keeps a stray pixel from widening a cell. */
function dropSpecks(img, minArea) {
  const { list } = components(img);
  for (const c of list) {
    if (c.area >= minArea) continue;
    for (let yy = c.y; yy < c.y + c.h; yy++) {
      for (let xx = c.x; xx < c.x + c.w; xx++) {
        img.px[(yy * img.w + xx) * 4 + 3] = 0;
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Splitting and measuring
// ---------------------------------------------------------------------------
/**
 * Splits the strip into `count` slices at empty columns. A cut only happens on
 * a column with no opaque pixel, so no limb or effect is ever clipped.
 */
function columnSlices(img, count) {
  const counts = new Array(img.w).fill(0);
  for (let x = 0; x < img.w; x++) {
    for (let y = 0; y < img.h; y++) {
      if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) counts[x]++;
    }
  }
  const cuts = [0];
  for (let i = 1; i < count; i++) {
    const expected = Math.round(img.w * i / count);
    const radius = Math.round(img.w / count * 0.45);
    let best = expected, bestClear = 0;
    for (let x = Math.max(1, expected - radius); x < Math.min(img.w - 1, expected + radius); x++) {
      if (counts[x] !== 0) continue;
      let run = 0;
      while (x + run < img.w && counts[x + run] === 0) run++;
      if (run > bestClear) { bestClear = run; best = x + Math.floor(run / 2); }
    }
    cuts.push(best);
  }
  cuts.push(img.w);
  cuts.sort((a, b) => a - b);
  const slices = [];
  for (let i = 0; i < count; i++) {
    const x0 = cuts[i], x1 = cuts[i + 1];
    let minX = x1, maxX = x0, minY = img.h, maxY = -1;
    for (let x = x0; x < x1; x++) {
      for (let y = 0; y < img.h; y++) {
        if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < minX) return { error: `slice ${i + 1} is empty` };
    slices.push({ x: minX, y: minY, w: maxX - minX + 1, h: maxY - minY + 1 });
  }
  return { slices };
}

/**
 * Alpha-weighted median column: the fighter's body is the dense mass, while a
 * shockwave or lightning branch is sparse and cannot pull the anchor over.
 */
function bodyCenter(img, slice) {
  const counts = [];
  let total = 0;
  for (let x = slice.x; x < slice.x + slice.w; x++) {
    let c = 0;
    for (let y = slice.y; y < slice.y + slice.h; y++) {
      if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) c++;
    }
    counts.push(c);
    total += c;
  }
  let acc = 0;
  for (let i = 0; i < counts.length; i++) {
    acc += counts[i];
    if (acc >= total / 2) return slice.x + i;
  }
  return slice.x + slice.w / 2;
}

/** Top of the body, sampled only around the torso so effects do not count. */
function bodyHeight(img, slice, center) {
  const band = Math.max(30, Math.round(slice.w * 0.2));
  let top = slice.y + slice.h;
  for (let x = Math.round(center - band); x <= Math.round(center + band); x++) {
    if (x < slice.x || x >= slice.x + slice.w) continue;
    for (let y = slice.y; y < slice.y + slice.h; y++) {
      if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) {
        if (y < top) top = y;
        break;
      }
    }
  }
  return slice.y + slice.h - top;
}

// ---------------------------------------------------------------------------
// Import
// ---------------------------------------------------------------------------
function importSheet(options) {
  const outFile = skillFile(options.fighter, options.move);
  if (path.resolve(options.input) === outFile) {
    throw new Error('Use --strip for an existing gameplay sheet or supply a separate input PNG.');
  }
  const columns = Number(options.columns || 5);
  let img = decodePng(options.input);
  keyBackground(img, options.key || 'green');
  img = trimBorders(img, 3);
  dropSpecks(img, 40);

  const grouped = columnSlices(img, columns);
  if (grouped.error) throw new Error(`${options.fighter}/${options.move}: ${grouped.error}`);
  const frames = grouped.slices.map((slice) => {
    const center = bodyCenter(img, slice);
    return { slice, center, bodyH: bodyHeight(img, slice, center) };
  });

  if (process.env.SKILL_DEBUG) {
    console.log(frames.map((f, i) => `frame ${i + 1}: ${f.slice.w}x${f.slice.h} body center ${Math.round(f.center)} height ${f.bodyH}`).join('\n'));
  }

  const heights = frames.map((f) => f.bodyH);
  // The tallest pose sets the sheet scale, so a crouching wind-up or recovery
  // reads as shorter on screen instead of inflating the whole fighter.
  const scaleH = Math.max(...heights);
  const spread = Math.max(...heights) / Math.max(1, Math.min(...heights));
  if (spread > 1.45) {
    console.log(`note ${options.fighter}/${options.move}: pose heights span ${spread.toFixed(2)}x`);
  }

  // Symmetric room around the body centre, so the anchor is the cell centre and
  // no effect can reach a cell edge.
  let half = 0;
  for (const f of frames) {
    half = Math.max(half, f.center - f.slice.x, f.slice.x + f.slice.w - f.center);
  }
  half = Math.ceil(half);
  const cellW = half * 2 + PAD * 2;
  const cellH = Math.max(...frames.map((f) => f.slice.h)) + PAD * 2;
  const sheetW = cellW * columns;
  const out = Buffer.alloc(sheetW * cellH * 4);
  const feet = [];
  const feetY = [];
  const centers = [];
  const rects = [];

  frames.forEach((f, index) => {
    const cellX = index * cellW;
    const dstX = cellX + PAD + half - Math.round(f.center - f.slice.x);
    const dstY = cellH - PAD - f.slice.h;
    feet.push(PAD + half);
    feetY.push(cellH - PAD);
    centers.push(PAD + half);
    rects.push(`Rect2(${cellX}, 0, ${cellW}, ${cellH})`);
    for (let y = 0; y < f.slice.h; y++) {
      for (let x = 0; x < f.slice.w; x++) {
        const sx = f.slice.x + x;
        const sy = f.slice.y + y;
        const si = (sy * img.w + sx) * 4;
        if (img.px[si + 3] <= ALPHA_MIN) continue;
        const dx = dstX + x;
        const dy = dstY + y;
        if (dx < cellX || dx >= cellX + cellW || dy < 0 || dy >= cellH) {
          throw new Error(`${options.fighter}/${options.move}: frame ${index + 1} overflows its cell`);
        }
        const di = (dy * sheetW + dx) * 4;
        out[di] = img.px[si];
        out[di + 1] = img.px[si + 1];
        out[di + 2] = img.px[si + 2];
        out[di + 3] = img.px[si + 3];
      }
    }
    const edge = 2;
    for (let y = 0; y < cellH; y++) {
      for (let x = 0; x < edge; x++) {
        if (out[(y * sheetW + cellX + x) * 4 + 3] > ALPHA_MIN
          || out[(y * sheetW + cellX + cellW - 1 - x) * 4 + 3] > ALPHA_MIN) {
          throw new Error(`${options.fighter}/${options.move}: frame ${index + 1} touches a cell edge`);
        }
      }
    }
  });

  encodePng(outFile, sheetW, cellH, out);

  const manifest = fs.existsSync(MANIFEST) ? JSON.parse(fs.readFileSync(MANIFEST, 'utf8')) : {};
  manifest[`${options.fighter}/skill_${options.move}`] = {
    path: relRes(outFile),
    count: columns,
    cols: columns,
    rows: 1,
    cell_w: cellW,
    cell_h: cellH,
    scale_h: Math.round(scaleH),
    feet,
    feet_y: feetY,
    centers,
    rects,
    source: { w: img.w, h: img.h },
  };
  fs.mkdirSync(path.dirname(MANIFEST), { recursive: true });
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  writeTable();
  console.log(`${options.fighter}/${options.move}: ${img.w}x${img.h} -> ${columns} frames, cell ${cellW}x${cellH}, body ${Math.round(scaleH)}px`);
  return outFile;
}

// ---------------------------------------------------------------------------
// Pre-aligned strips
// ---------------------------------------------------------------------------
/**
 * Imports a skill drawn as a ready-made horizontal strip of equal cells.
 *
 * Unlike --import this trusts the artist's frame layout: every cell keeps its
 * own composition (the pose, the ground line and the effect stay exactly where
 * they were drawn). Godot applies transparent margins to the frames while
 * drawing. `--vfx` uses the same grid and margins to align both sheets.
 */
function importStrip(options) {
  const columns = Number(options.columns || 5);
  if (!columns || columns < 1) throw new Error('--columns must be at least 1');
  let chars = decodePng(options.input);
  if (options.key && options.key !== 'none') chars = keyBackground(chars, options.key);
  const cellW = Math.floor(chars.w / columns);
  const cellH = chars.h;
  if (cellW * columns !== chars.w) {
    throw new Error(`${options.fighter}/${options.move}: ${chars.w}px is not ${columns} equal cells`);
  }

  let vfx = null;
  if (options.vfx) {
    vfx = decodePng(options.vfx);
    if (options.key && options.key !== 'none') vfx = keyBackground(vfx, options.key);
    if (vfx.w !== chars.w || vfx.h !== chars.h) {
      throw new Error(`${options.fighter}/${options.move}: vfx strip is ${vfx.w}x${vfx.h}, art is ${chars.w}x${chars.h}`);
    }
  }

  const frames = [];
  for (let i = 0; i < columns; i++) {
    const area = { x: i * cellW, y: 0, w: cellW, h: cellH };
    const bbox = pixelBounds(chars, area);
    if (bbox === null) throw new Error(`${options.fighter}/${options.move}: frame ${i + 1} is empty`);
    const center = bodyCenter(chars, bbox);
    frames.push({
      center: center - area.x,
      bottom: bodyBottom(chars, bbox, center) + 1,
      bodyH: bodyHeight(chars, bbox, center),
    });
  }

  const scaleH = Math.max(...frames.map((f) => f.bodyH));
  // The artist already placed every pose on one ground line and kept the body
  // where it belongs inside its cell, so the whole strip shares one anchor.
  // Re-centring each frame would slide a lunge sideways and re-ground a crouch.
  const bottom = median(frames.map((f) => f.bottom));
  const feet = frames.map(() => PAD + Math.round(cellW / 2));
  const feetY = frames.map(() => PAD + Math.round(bottom));
  const centers = frames.map(() => PAD + Math.round(cellW / 2));
  const rects = [];
  for (let i = 0; i < columns; i++) rects.push(`Rect2(${i * cellW}, 0, ${cellW}, ${cellH})`);

  const outFile = skillFile(options.fighter, options.move);
  const vfxFile = skillFile(options.fighter, options.move, '_vfx');
  const keyed = options.key && options.key !== 'none';
  if (keyed || path.resolve(options.input) !== outFile) encodePng(outFile, chars.w, chars.h, chars.px);
  if (vfx !== null && (keyed || path.resolve(options.vfx) !== vfxFile)) encodePng(vfxFile, vfx.w, vfx.h, vfx.px);

  const manifest = fs.existsSync(MANIFEST) ? JSON.parse(fs.readFileSync(MANIFEST, 'utf8')) : {};
  manifest[`${options.fighter}/skill_${options.move}`] = {
    path: relRes(outFile),
    count: columns,
    cols: columns,
    rows: 1,
    cell_w: cellW,
    cell_h: cellH,
    padding: PAD,
    scale_h: Math.round(scaleH),
    feet,
    feet_y: feetY,
    centers,
    rects,
    source: { w: chars.w, h: chars.h },
    vfx: vfx === null ? null : {
      path: relRes(vfxFile),
      count: columns,
      cell_w: cellW,
      cell_h: cellH,
    },
  };
  fs.mkdirSync(path.dirname(MANIFEST), { recursive: true });
  fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + '\n');
  writeTable();
  console.log(`${options.fighter}/${options.move}: ${columns} cells of ${cellW}x${cellH}, body ${Math.round(scaleH)}px${vfx === null ? '' : ' + vfx'}`);
  return outFile;
}

/** Tight alpha bounds of one cell, or null when the cell is fully empty. */
function pixelBounds(img, area) {
  let minX = area.x + area.w, minY = area.y + area.h, maxX = -1, maxY = -1;
  for (let y = area.y; y < area.y + area.h; y++) {
    for (let x = area.x; x < area.x + area.w; x++) {
      if (img.px[(y * img.w + x) * 4 + 3] <= ALPHA_MIN) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < minX) return null;
  return { x: minX, y: minY, w: maxX - minX + 1, h: maxY - minY + 1 };
}

/** Lowest body pixel in the torso band, so ground effects cannot set it. */
function bodyBottom(img, slice, center) {
  const band = Math.max(30, Math.round(slice.w * 0.2));
  let bottom = slice.y;
  for (let x = Math.round(center - band); x <= Math.round(center + band); x++) {
    if (x < slice.x || x >= slice.x + slice.w) continue;
    for (let y = slice.y + slice.h - 1; y >= slice.y; y--) {
      if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) {
        if (y > bottom) bottom = y;
        break;
      }
    }
  }
  return bottom;
}

// ---------------------------------------------------------------------------
// Table
// ---------------------------------------------------------------------------
function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor(sorted.length / 2)];
}
function relRes(file) { return 'res://' + path.relative(ROOT, file).split(path.sep).join('/'); }

function writeTable() {
  const manifest = fs.existsSync(MANIFEST) ? JSON.parse(fs.readFileSync(MANIFEST, 'utf8')) : {};
  const entries = [];
  const vfxEntries = [];
  for (const [key, sheet] of Object.entries(manifest)) {
    const padding = sheet.padding || 0;
    const margin = padding === 0 ? '' : `"margin": Rect2(${padding}, ${padding}, ${2 * padding}, ${2 * padding}), `;
    if (sheet.vfx) {
      vfxEntries.push(
        `\t"${key}": {"h": ${sheet.vfx.cell_h + 2 * padding}, "scale_h": ${sheet.scale_h}, "path": "${sheet.vfx.path}", ` +
        `${margin}"frames": [${sheet.rects.join(', ')}]},`
      );
    }
    entries.push(
      `\t"${key}": {"h": ${sheet.cell_h + 2 * padding}, "scale_h": ${sheet.scale_h}, "path": "${sheet.path}", ` +
      `"feet": [${sheet.feet.join(', ')}], "feet_y": [${sheet.feet_y.join(', ')}], ` +
      `"centers": [${sheet.centers.join(', ')}], ${margin}"frames": [${sheet.rects.join(', ')}]},`
    );
  }
  const body = `class_name FighterSkillData\nextends RefCounted\n\n` +
    `## Equal-cell tables for the per-fighter Special and Ultimate skill sheets.\n` +
    `## Generated by tools/skill_sheets.js. Do not hand edit.\n` +
    `## scale_h is the height of the fighter's body inside a cell, used to\n` +
    `## normalise every sheet to the same on-screen figure height.\nconst SHEETS := {\n` +
    entries.join('\n') + '\n}\n\n' +
    `## Effect sheet for the same move, cut on the move's frame grid so effect\n` +
    `## frame i belongs over character frame i.\nconst VFX := {\n` +
    (vfxEntries.length ? vfxEntries.join('\n') : '\t') + '\n}\n\n\n' +
    `static func sheet(char_id: String, sheet_name: String) -> Dictionary:\n` +
    `\treturn SHEETS.get("%s/%s" % [char_id, sheet_name], {})\n\n\n` +
    `static func vfx(char_id: String, move_name: String) -> Dictionary:\n` +
    `\treturn VFX.get("%s/%s" % [char_id, move_name], {})\n`;
  fs.writeFileSync(path.join(ROOT, 'scripts', 'fighter_skill_data.gd'), body);
  console.log(`wrote ${entries.length} skill sheet table entries`);
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------
function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

if (process.argv.includes('--table')) {
  writeTable();
} else if (process.argv.includes('--strip')) {
  const fighter = arg('fighter');
  const move = arg('move');
  const input = arg('strip');
  const vfx = arg('vfx');
  if (!fighter || !move || !input) {
    console.error('usage: --strip <art.png> [--vfx <vfx.png>] --fighter <id> --move <special|ultimate> --columns 5');
    process.exit(1);
  }
  importStrip({ fighter, move, input, vfx, key: arg('key'), columns: arg('columns') || 5 });
} else if (process.argv.includes('--import')) {
  const fighter = arg('fighter');
  const move = arg('move');
  const input = arg('import');
  if (!fighter || !move || !input) {
    console.error('usage: --import <png> --fighter <id> --move <special|ultimate> [--key green|magenta] [--columns 5]');
    process.exit(1);
  }
  importSheet({ fighter, move, input, key: arg('key') || 'green', columns: arg('columns') || 5 });
} else {
  console.log('usage: --import <png> --fighter <id> --move <special|ultimate> [--key green|magenta] [--columns 5]');
  console.log('       --table');
}
