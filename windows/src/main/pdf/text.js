// Text- und Zeichenhilfen für PDFKit, so dass Maße und Umbrüche denen der Mac-App (NSAttributedString) entsprechen.
// Koordinaten wie in der Mac-App nach dem Spiegeln: Ursprung oben links, y nach unten, Punkt (1/72 Zoll).
const fs = require('fs');
const path = require('path');
const fontkit = require('fontkit');

const RES = path.join(__dirname, '..', '..', '..', 'resources', 'fonts');
const WINF = path.join(process.env.WINDIR || 'C:\\Windows', 'Fonts');

function pick(cands) {
  for (const c of cands) { const p = path.isAbsolute(c) ? c : path.join(RES, c); try { if (fs.existsSync(p)) return p; } catch (e) { /* */ } }
  return null;
}

// Windows-Schriften bevorzugen (wie Vorlage), sonst mitgelieferte metrisch gleiche Schriften
const FILES = {
  'arial': [path.join(WINF, 'arial.ttf'), 'LiberationSans-Regular.ttf'],
  'arial-bold': [path.join(WINF, 'arialbd.ttf'), 'LiberationSans-Bold.ttf'],
  'arial-black': [path.join(WINF, 'ariblk.ttf'), path.join(WINF, 'arialbd.ttf'), 'LiberationSans-Bold.ttf'],
  'calibri': [path.join(WINF, 'calibri.ttf'), 'Carlito-Regular.ttf'],
  'calibri-bold': [path.join(WINF, 'calibrib.ttf'), 'Carlito-Bold.ttf'],
  'calibri-light': [path.join(WINF, 'calibril.ttf'), path.join(WINF, 'calibri.ttf'), 'Carlito-Regular.ttf'],
  'symbol': [path.join(WINF, 'seguisym.ttf'), 'DejaVuSans.ttf'],
  'symbol-bold': [path.join(WINF, 'seguisym.ttf'), 'DejaVuSans-Bold.ttf'],
};

const cache = {};
function load(key) {
  if (!cache[key]) {
    const p = pick(FILES[key]);
    cache[key] = { key, path: p, font: fontkit.create(fs.readFileSync(p)) };
  }
  return cache[key];
}

class Kit {
  constructor(doc) {
    this.doc = doc;
    this.registered = new Set();
  }
  _use(key) {
    const f = load(key);
    if (!this.registered.has(key)) { this.doc.registerFont(key, f.path); this.registered.add(key); }
    return f;
  }
  /// Schrift wie VPReport.font / ETCReport.font
  calibri(size, bold = false, light = false) { return { key: light ? 'calibri-light' : (bold ? 'calibri-bold' : 'calibri'), size, bold }; }
  arial(family, size, bold) { return { key: family === 'Arial Black' ? 'arial-black' : (bold ? 'arial-bold' : 'arial'), size, bold, lead: true }; }

  metrics(f) {
    const ft = load(f.key).font, u = ft.unitsPerEm;
    const asc = ft.ascent / u * f.size, desc = -ft.descent / u * f.size, gap = Math.max(0, ft.lineGap) / u * f.size;
    return { asc, desc, gap, lineH: asc + desc + (f.lead ? gap : 0) };
  }
  lineHeight(f) { return this.metrics(f).lineH; }

  /// Text in Läufe je Schrift zerlegen (fehlende Zeichen aus der Symbolschrift)
  runs(s, f) {
    const prim = load(f.key).font;
    const symKey = f.bold ? 'symbol-bold' : 'symbol';
    const out = [];
    for (const ch of s) {
      const cp = ch.codePointAt(0);
      const key = (cp < 0x80 || prim.hasGlyphForCodePoint(cp)) ? f.key : symKey;
      if (out.length && out[out.length - 1].key === key) out[out.length - 1].text += ch;
      else out.push({ key, text: ch });
    }
    return out;
  }
  width(s, f) {
    let w = 0;
    for (const r of this.runs(s, f)) {
      const ft = load(r.key).font;
      w += ft.layout(r.text).advanceWidth / ft.unitsPerEm * f.size;
    }
    return w;
  }

  /// Zeilenumbruch wie NSLayoutManager (Wortumbruch, zu lange Wörter zeichenweise)
  lines(s, f, w, wrap = true) {
    const out = [];
    const split = (tok) => {
      const parts = []; let part = '';
      for (const ch of tok) { if (part && this.width(part + ch, f) > w + 0.01) { parts.push(part); part = ''; } part += ch; }
      parts.push(part); return parts;
    };
    for (const para of String(s).split(/\r\n|\n|\r|\u2028/)) {
      if (!wrap || w == null || para === '') { out.push(para); continue; }
      const tokens = para.match(/[^\s\-\/]*[\-\/]+|[^\s\-\/]+|\s+/g) || [para];
      let line = '';
      for (const tok of tokens) {
        if (/^\s+$/.test(tok)) { line += tok; continue; }
        const empty = line.trim() === '';
        if (this.width((line + tok).replace(/\s+$/, ''), f) <= w + 0.01) { line += tok; continue; }
        if (!empty) out.push(line.replace(/\s+$/, ''));
        const base = empty ? line : '';
        if (this.width(base + tok, f) > w + 0.01) {
          const parts = split(tok);
          for (let i = 0; i < parts.length - 1; i++) out.push(parts[i]);
          line = parts[parts.length - 1];
        } else line = base + tok;
      }
      out.push(line.replace(/\s+$/, ''));
    }
    return out;
  }
  height(s, f, w, wrap = true) {
    if (s == null || s === '') return 0;
    return this.lines(s, f, w, wrap).length * this.lineHeight(f);
  }

  _fill(color) {
    if (Array.isArray(color)) {
      this.doc.fillColor([color[0] * 255, color[1] * 255, color[2] * 255], color.length > 3 ? color[3] : 1);
    } else this.doc.fillColor(color || 'black', 1);
  }

  /// Text zeichnen: (x, y) = linke obere Ecke der ersten Zeile; o.w Umbruchbreite; o.align; o.maxH Höhe begrenzen
  text(s, f, x, y, o = {}) {
    if (s == null || s === '') return 0;
    const m = this.metrics(f);
    const w = o.w == null ? 100000 : o.w;
    let ls = this.lines(s, f, w, o.wrap !== false);
    if (o.maxH != null) {
      const n = Math.max(1, Math.floor((o.maxH + 0.01) / m.lineH));
      if (ls.length > n) ls = ls.slice(0, n);
    }
    const doc = this.doc;
    if (o.clip) { doc.save(); doc.rect(o.clip[0], o.clip[1], o.clip[2], o.clip[3]).clip(); }
    let ly = y;
    for (const line of ls) {
      let lx = x;
      if (o.align === 'center' || o.align === 'right') {
        const lw = this.width(line, f);
        lx = o.align === 'center' ? x + (w - lw) / 2 : x + w - lw;
      }
      for (const r of this.runs(line, f)) {
        this._use(r.key);
        doc.font(r.key).fontSize(f.size);
        this._fill(o.color);
        doc.text(r.text, lx, ly + m.asc, { lineBreak: false, baseline: 'alphabetic', lineGap: 0 });
        const ft = load(r.key).font;
        lx += ft.layout(r.text).advanceWidth / ft.unitsPerEm * f.size;
      }
      ly += m.lineH;
    }
    if (o.clip) doc.restore();
    return ls.length * m.lineH;
  }

  // ---- Grafik
  stroke(color, lw) {
    const c = Array.isArray(color) ? [color[0] * 255, color[1] * 255, color[2] * 255] : (color || 'black');
    this.doc.strokeColor(c, Array.isArray(color) && color.length > 3 ? color[3] : 1).lineWidth(lw);
  }
  line(x1, y1, x2, y2, color = 'black', lw = 1) {
    this.doc.save(); this.stroke(color, lw); this.doc.moveTo(x1, y1).lineTo(x2, y2).stroke(); this.doc.restore();
  }
  fillRect(x, y, w, h, color) { this.doc.save(); this._fill(color); this.doc.rect(x, y, w, h).fill(); this.doc.restore(); }
  strokeRect(x, y, w, h, color, lw) { this.doc.save(); this.stroke(color, lw); this.doc.rect(x, y, w, h).stroke(); this.doc.restore(); }
  roundRect(x, y, w, h, r, fill, stroke, lw = 0.7) {
    r = Math.min(r, w / 2, h / 2);
    const d = this.doc;
    if (fill) { d.save(); this._fill(fill); d.roundedRect(x, y, w, h, r).fill(); d.restore(); }
    if (stroke) { d.save(); this.stroke(stroke, lw); d.roundedRect(x, y, w, h, r).stroke(); d.restore(); }
  }
  /// Bild (Buffer JPEG/PNG) in Rechteck zeichnen
  image(img, x, y, w, h) { this.doc.image(img.data || img, x, y, { width: w, height: h }); }
}

/// Bildgröße bestimmen (JPEG/PNG) – PDFKit liest die Datei einmal
function imageInfo(doc, buf) {
  try { const im = doc.openImage(buf); return { data: im, width: im.width, height: im.height }; } catch (e) { return null; }
}

module.exports = { Kit, imageInfo, load };
