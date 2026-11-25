#!/usr/bin/env node
/*
 * MYTHRAVEX sprite sheet repacker / validator.
 *
 *   node tools/fighter_sheets.js --repack     rebuild frame and spacing metadata
 *   node tools/fighter_sheets.js --validate   check metadata against the source PNGs
 *   node tools/fighter_sheets.js --spacing    refresh body geometry only
 *   node tools/fighter_sheets.js --report     print source frame layout only
 *
 * Source PNGs are never modified. Every source sheet is read as RGBA, its
 * poses are found from the alpha channel (connected components), filtered to
 * one component per pose, then redrawn into a regular grid of equal cells with
 * transparent padding. Each pose is bottom aligned and its standing foot is
 * placed on a shared vertical guide, so frames do not jitter or clip.
 *
 * Godot reads the original PNGs and applies the same layout in memory using
 * the generated frame tables. This tool does not write another set of PNGs.
 */
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const ROOT = path.resolve(__dirname, '..');
const PAD_X = 8;
const MAX_COLUMNS = 6;

const FIGHTERS = [
  { id: 'kaelen', dir: 'MythRavex/Fighters/Player 1/Kaelen' },
  { id: 'kurogane', dir: 'MythRavex/Fighters/Player 1/Kurogane' },
  { id: 'nyx', dir: 'MythRavex/Fighters/Player 1/Nyx' },
  { id: 'seraphine', dir: 'MythRavex/Fighters/Player 1/Seraphine' },
  { id: 'zephyr', dir: 'MythRavex/Fighters/Player 1/Zephyr' },
  { id: 'axiom', dir: 'MythRavex/Fighters/Player 2/Axiom' },
  { id: 'brakka', dir: 'MythRavex/Fighters/Player 2/Brakka' },
  { id: 'raze', dir: 'MythRavex/Fighters/Player 2/Raze' },
  { id: 'vek', dir: 'MythRavex/Fighters/Player 2/Vek' },
  { id: 'volt', dir: 'MythRavex/Fighters/Player 2/Volt' },
];

// Animations used by the battle, plus the poses that exist in the art but are
// not wired into a clip yet (kept so the tables describe every usable sheet).
const ANIMS = [
  'idle', 'walk', 'run', 'jump', 'crouch', 'block', 'crouch_block',
  'spunch', 'skick', 'hit_reaction', 'knockback', 'knockdown', 'get_up',
];
const EXTRA_ANIMS = ['hit_reaction', 'knockdown', 'get_up', 'block'];

// ---------------------------------------------------------------------------
// PNG
// ---------------------------------------------------------------------------

function decodePng(file) {
  const b = fs.readFileSync(file);
  let off = 8;
  let w = 0, h = 0, bitDepth = 0, colorType = 0, interlace = 0;
  const idat = [];
  while (off < b.length) {
    const len = b.readUInt32BE(off);
    const type = b.toString('ascii', off + 4, off + 8);
    const data = b.subarray(off + 8, off + 8 + len);
    if (type === 'IHDR') {
      w = data.readUInt32BE(0);
      h = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
      interlace = data[12];
    } else if (type === 'IDAT') {
      idat.push(data);
    } else if (type === 'IEND') {
      break;
    }
    off += 12 + len;
  }
  if (bitDepth !== 8 || colorType !== 6 || interlace !== 0) {
    throw new Error(`${file}: expected 8-bit RGBA non-interlaced, got bit${bitDepth} ct${colorType} inter${interlace}`);
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = w * 4;
  const px = Buffer.alloc(w * h * 4);
  let pos = 0;
  for (let y = 0; y < h; y++) {
    const filter = raw[pos++];
    const row = raw.subarray(pos, pos + stride);
    pos += stride;
    const o = y * stride;
    const prev = o - stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= 4 ? px[o + x - 4] : 0;
      const up = y > 0 ? px[prev + x] : 0;
      const c = x >= 4 && y > 0 ? px[prev + x - 4] : 0;
      let v = row[x];
      if (filter === 1) v += a;
      else if (filter === 2) v += up;
      else if (filter === 3) v += (a + up) >> 1;
      else if (filter === 4) {
        const p = a + up - c;
        const pa = Math.abs(p - a);
        const pb = Math.abs(p - up);
        const pc = Math.abs(p - c);
        v += pa <= pb && pa <= pc ? a : pb <= pc ? up : c;
      }
      px[o + x] = v & 255;
    }
  }
  return { w, h, px };
}

// ---------------------------------------------------------------------------
// Pose detection
// ---------------------------------------------------------------------------

const ALPHA_MIN = 8;

function findPoses(img) {
  const { w, h, px } = img;
  const labels = new Int32Array(w * h).fill(-1);
  const stack = new Int32Array(w * h);
  const raw = [];
  for (let i = 0; i < w * h; i++) {
    if (labels[i] !== -1 || px[i * 4 + 3] <= ALPHA_MIN) continue;
    const id = raw.length;
    let sp = 0;
    stack[sp++] = i;
    labels[i] = id;
    let minX = w, minY = h, maxX = -1, maxY = -1, area = 0;
    while (sp > 0) {
      const p = stack[--sp];
      const x = p % w;
      const y = (p / w) | 0;
      area++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const nx = x + dx;
          const ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          const q = ny * w + nx;
          if (labels[q] !== -1 || px[q * 4 + 3] <= ALPHA_MIN) continue;
          labels[q] = id;
          stack[sp++] = q;
        }
      }
    }
    raw.push({ x: minX, y: minY, w: maxX - minX + 1, h: maxY - minY + 1, area, label: id });
  }
  const maxArea = raw.reduce((m, b) => Math.max(m, b.area), 0);
  const poses = raw.filter((b) => {
    const fill = b.area / (b.w * b.h);
    // Compression halos and grid separator streaks are sparse and tiny; a real
    // pose is a dense silhouette.
    return b.area >= Math.max(900, maxArea * 0.05) && fill >= 0.08;
  });
  return { poses: sortReadingOrder(poses, h), labels, spriteCount: raw.length, dropped: raw.length - poses.length };
}

function sortReadingOrder(poses, imageH) {
  const threshold = Math.max(60, imageH * 0.2);
  const sorted = [...poses].sort((a, b) => a.y - b.y || a.x - b.x);
  const rows = [];
  for (const pose of sorted) {
    const row = rows[rows.length - 1];
    if (!row || pose.y - row.top > threshold) rows.push({ top: pose.y, poses: [pose] });
    else row.poses.push(pose);
  }
  const ordered = [];
  for (const row of rows) ordered.push(...row.poses.sort((a, b) => a.x - b.x));
  return ordered;
}

/** x of the standing foot: centre of the alpha pixels in the bottom band. */
function footX(img, pose) {
  const band = Math.max(4, Math.round(pose.h * 0.06));
  const top = pose.y + pose.h - band;
  let sum = 0, count = 0;
  for (let y = top; y < pose.y + pose.h; y++) {
    for (let x = pose.x; x < pose.x + pose.w; x++) {
      if (img.px[(y * img.w + x) * 4 + 3] > ALPHA_MIN) {
        sum += x;
        count++;
      }
    }
  }
  return count ? sum / count : pose.x + pose.w / 2;
}

// ---------------------------------------------------------------------------
// Repack
// ---------------------------------------------------------------------------

function repackSheet(fighter, anim) {
  const file = path.join(ROOT, fighter.dir, `${anim}.png`);
  if (!fs.existsSync(file)) return { missing: true, file };
  const img = decodePng(file);
  const { poses, labels, spriteCount, dropped } = findPoses(img);
  if (!poses.length) throw new Error(`${fighter.id}/${anim}: no poses found`);

  const info = poses.map((p) => {
    const fx = footX(img, p);
    return {
      ...p,
      foot: fx,
      left: Math.max(0, fx - p.x),
      right: Math.max(0, p.x + p.w - fx),
      px: img.px,
    };
  });
  const maxW = Math.max(...info.map((p) => p.w));
  const cellH = Math.max(...info.map((p) => p.h));
  // Every pose is centred in an equal cell; the foot anchor stays per frame so
  // the standing foot does not drift while the cell itself stays tight.
  const cellW = maxW + PAD_X * 2;
  const cols = Math.min(info.length, MAX_COLUMNS);
  const rows = Math.ceil(info.length / cols);
  const sheetW = cols * cellW;
  const sheetH = rows * cellH;
  const out = Buffer.alloc(sheetW * sheetH * 4);
  const eraseRuns = [];

  info.forEach((pose, index) => {
    const col = index % cols;
    const row = Math.floor(index / cols);
    const offsetX = Math.floor((cellW - pose.w) / 2);
    const feetInside = offsetX + (pose.foot - pose.x);
    pose.feetInside = Math.round(feetInside);
    const dstX = col * cellW + offsetX;
    const dstY = row * cellH + (cellH - pose.h);
    for (let y = 0; y < pose.h; y++) {
      const sy = pose.y + y;
      const dy = dstY + y;
      let runStart = -1;
      for (let x = 0; x < pose.w; x++) {
        const sx = pose.x + x;
        const dx = dstX + x;
        const pixel = sy * img.w + sx;
        const si = pixel * 4;
        const alpha = img.px[si + 3];
        // Only this pose's own pixels: two poses can have overlapping bounding
        // boxes, and a box copy would drag a neighbour's limb into the cell.
        const keep = labels[pixel] === pose.label;
        if (alpha > 0 && !keep) {
          if (runStart < 0) runStart = dx;
          continue;
        }
        if (runStart >= 0) {
          eraseRuns.push(runStart, dy, dx - runStart);
          runStart = -1;
        }
        if (!keep) continue;
        const di = (dy * sheetW + dx) * 4;
        out[di] = img.px[si];
        out[di + 1] = img.px[si + 1];
        out[di + 2] = img.px[si + 2];
        out[di + 3] = img.px[si + 3];
      }
      if (runStart >= 0) eraseRuns.push(runStart, dy, dstX + pose.w - runStart);
    }
  });

  return {
    file, source: { w: img.w, h: img.h }, spriteCount, dropped,
    count: info.length, cols, rows, cellW, cellH, sheetW, sheetH,
    feet: info.map((p) => p.feetInside),
    poses: info.map((p) => ({ x: p.x, y: p.y, w: p.w, h: p.h })),
    out, eraseRuns,
  };
}

function relRes(file) {
  return 'res://' + path.relative(ROOT, file).split(path.sep).join('/');
}

function tableEntry(result, key) {
  const frames = [];
  for (let i = 0; i < result.count; i++) {
    const col = i % result.cols;
    const row = Math.floor(i / result.cols);
    frames.push(`Rect2(${col * result.cellW}, ${row * result.cellH}, ${result.cellW}, ${result.cellH})`);
  }
  const sources = result.poses.map(({ x, y, w, h }) => `Rect2i(${x}, ${y}, ${w}, ${h})`);
  const lines = [
    `\t"${key}": {`,
    `\t\t"h": ${result.cellH}, "path": "${relRes(result.file)}",`,
    `\t\t"feet": [${result.feet.join(', ')}],`,
    `\t\t"frames": [${frames.join(', ')}],`,
    `\t\t"source_frames": [${sources.join(', ')}],`,
    `\t\t"atlas_size": Vector2i(${result.sheetW}, ${result.sheetH}),`,
  ];
  if (result.eraseRuns.length) {
    // A compressed stream of x, y, width triples for visible debris in the
    // source crops. Storing coordinates keeps the original PNGs authoritative.
    const bytes = Buffer.alloc(result.eraseRuns.length * 4);
    result.eraseRuns.forEach((value, i) => bytes.writeInt32LE(value, i * 4));
    const packed = zlib.deflateSync(bytes).toString('base64');
    lines.push(`\t\t"erase_runs_bytes": ${bytes.length},`);
    lines.push(`\t\t"erase_runs": "${packed}",`);
  }
  return lines.concat('\t},').join('\n');
}

function median(values) {
  values.sort((a, b) => a - b);
  return values[Math.floor(values.length / 2)];
}

// Use the opaque upper-torso rows of a pose. Trim the outer pixels in each
// row and take the median so a weapon, extended arm, or particle doesn't
// set the centre of the body or the distance the opponent can approach.
function measureTorso(img, x0, y0, width, height, foot, trimFraction) {
  const rows = [];
  for (let y = 0; y < height; y += 2) {
    const opaque = [];
    for (let x = 0; x < width; x += 2) {
      if (img.px[((y0 + y) * img.w + x0 + x) * 4 + 3] >= 128) opaque.push(x);
    }
    if (opaque.length < 5) continue;
    const trim = Math.floor((opaque.length - 1) * trimFraction);
    rows.push({
      y,
      left: opaque[trim],
      center: opaque[Math.floor(opaque.length / 2)],
      right: opaque[opaque.length - 1 - trim],
    });
  }
  if (!rows.length) return { center: foot, left: 0, right: 0 };

  const top = rows[0].y;
  const poseHeight = rows[rows.length - 1].y - top;
  const upperTorso = rows.filter(row => row.y >= top + poseHeight * 0.26 && row.y <= top + poseHeight * 0.53);
  const sample = upperTorso.length ? upperTorso : rows;
  const center = median(sample.map(row => row.center));
  return {
    center,
    left: center - median(sample.map(row => row.left)),
    right: median(sample.map(row => row.right)) - center,
  };
}

function spacingEntry(key, sheet) {
  const { count, cols, cellW: width, cellH: height } = sheet;
  const img = { w: sheet.sheetW, px: sheet.out };
  // Hit reactions use a narrower torso sample so a flailing limb does not
  // push the attacker back.
  const hitReaction = key.endsWith('/hit_reaction') || key.endsWith('/knockback');
  const trimFraction = hitReaction ? 0.20 : 0.12;
  const frames = [];
  for (let i = 0; i < count; i++) {
    frames.push(measureTorso(img, (i % cols) * width, Math.floor(i / cols) * height, width, height, sheet.feet[i], trimFraction));
  }
  const centers = frames.map(frame => frame.center).join(', ');
  // The battle holds frame zero for crouch and plays the other poses.
  const usedFrames = key.endsWith('/crouch') ? frames.slice(0, 1) : frames;
  const left = Math.max(...usedFrames.map(frame => frame.left));
  const right = Math.max(...usedFrames.map(frame => frame.right));
  return `\t"${key}": {"centers": [${centers}], "radii": Vector2(${left}, ${right})},`;
}

function build(mode) {
  const tables = { main: [], extra: [], spacing: [] };
  const report = [];
  for (const fighter of FIGHTERS) {
    for (const anim of ANIMS) {
      const result = repackSheet(fighter, anim);
      if (result.missing) {
        report.push(`${fighter.id}/${anim}: MISSING ${result.file}`);
        if (mode === 'validate') process.exitCode = 1;
        continue;
      }
      report.push(
        `${fighter.id}/${anim}: ${result.source.w}x${result.source.h} -> ${result.count} frames ` +
        `${result.cols}x${result.rows} cell ${result.cellW}x${result.cellH} ` +
        `(components ${result.spriteCount}, dropped ${result.dropped})`
      );
      const key = `${fighter.id}/${anim}`;
      if (mode === 'repack' || mode === 'validate') {
        const table = EXTRA_ANIMS.includes(anim) ? tables.extra : tables.main;
        table.push(tableEntry(result, key));
      }
      if (mode !== 'report') tables.spacing.push(spacingEntry(key, result));
    }
  }
  console.log(report.join('\n'));
  if (mode === 'report') return;

  const lookup = 'static func sheet(char_id: String, sheet_name: String) -> Dictionary:\n';
  const simpleLookup = lookup + '\treturn SHEETS.get("%s/%s" % [char_id, sheet_name], {})\n';
  const generated = '## Generated by tools/fighter_sheets.js --repack. Do not hand edit.\n';
  const body = entries => 'const SHEETS := {\n' + entries.join('\n') + '\n}\n\n\n';
  const contents = {
    'fighter_spacing_data.gd':
      'extends RefCounted\n\n## Torso centres and left/right extents in atlas pixels.\n' +
      '## Generated by tools/fighter_sheets.js --spacing or --repack.\n' + body(tables.spacing) +
      'static func sheet(fighter_id: String, sheet_name: String) -> Dictionary:\n' +
      '\treturn SHEETS.get("%s/%s" % [fighter_id, sheet_name], {})\n',
  };
  if (mode !== 'spacing') {
    contents['fighter_animation_data.gd'] =
      'class_name FighterAnimationData\nextends RefCounted\n\n## Frame data for movement and attack sheets.\n' +
      generated + body(tables.main) + lookup +
      '\tvar key := "%s/%s" % [char_id, sheet_name]\n' +
      '\tif SHEETS.has(key):\n\t\treturn SHEETS[key]\n' +
      '\tvar extra := FighterExtraData.sheet(char_id, sheet_name)\n\tif not extra.is_empty():\n\t\treturn extra\n' +
      '\treturn FighterSkillData.sheet(char_id, sheet_name)\n';
    contents['fighter_extra_data.gd'] =
      'class_name FighterExtraData\nextends RefCounted\n\n## Frame data for hit, knockdown, get-up and guard sheets.\n' +
      generated + body(tables.extra) + simpleLookup;
  }
  for (const [name, data] of Object.entries(contents)) {
    const file = path.join(ROOT, 'scripts', name);
    if (mode === 'validate') {
      if (!fs.existsSync(file) || fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n') !== data) {
        console.error(`FAIL ${name}: refresh frame metadata with --repack`);
        process.exitCode = 1;
      }
    } else {
      fs.writeFileSync(file, data);
    }
  }
  console.log(`${mode === 'validate' ? 'Checked' : 'Wrote'} metadata for ${tables.spacing.length} sheets.`);
}

if (require.main === module) {
  const mode = process.argv.includes('--repack') ? 'repack'
    : process.argv.includes('--validate') ? 'validate'
    : process.argv.includes('--spacing') ? 'spacing' : 'report';
  build(mode);
}

module.exports = { FIGHTERS };
