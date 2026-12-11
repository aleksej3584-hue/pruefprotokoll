// Liest das Layout (Positionen, Schriften, Rahmen) aus einer installierten ETC-Berichtsvorlage (.rdlc).
const { DOMParser } = require('@xmldom/xmldom');

const num = (s) => { if (!s) return 0; const v = parseFloat(String(s)); return isNaN(v) ? 0 : v; };
const kids = (n, tag) => { const r = []; if (!n) return r; for (let c = n.firstChild; c; c = c.nextSibling) if (c.nodeType === 1 && (!tag || c.localName === tag)) r.push(c); return r; };
const kid = (n, tag) => kids(n, tag)[0] || null;
const txt = (n, tag) => { const k = kid(n, tag); return k ? k.textContent.trim() : ''; };

function borders(style) {
  // Reihenfolge: oben, links, unten, rechts
  const def = kid(style, 'Border');
  const side = (name) => {
    const b = kid(style, name);
    const pick = (t) => (b && kid(b, t)) ? txt(b, t) : (def ? txt(def, t) : '');
    const st = pick('Style'), w = pick('Width'), col = pick('Color');
    const width = (!st || st === 'None') ? 0 : (w ? num(w) : 1);
    return [width, col || 'Black'];
  };
  const s = ['TopBorder', 'LeftBorder', 'BottomBorder', 'RightBorder'].map(side);
  return { border: s.map((x) => x[0]), borderColor: s.map((x) => x[1]) };
}

function parse(xml) {
  const doc = new DOMParser().parseFromString(xml.replace(/^﻿/, ''), 'text/xml');
  const root = doc.documentElement;
  const out = { items: [], tables: {} };
  const visit = (n, ox, oy, group) => {
    const x = ox + num(txt(n, 'Left')), y = oy + num(txt(n, 'Top'));
    const w = num(txt(n, 'Width')), h = num(txt(n, 'Height'));
    const name = n.getAttribute('Name');
    const g = group || name;
    const hidden = ''; // Sichtbarkeit steuert etcreport.js selbst
    const style = kid(n, 'Style');
    const base = { group: g, x: +x.toFixed(4), y: +y.toFixed(4), w: +w.toFixed(4), h: +h.toFixed(4) };
    switch (n.localName) {
      case 'Rectangle': {
        out.items.push(Object.assign({ kind: 'rect' }, base, { bg: style ? txt(style, 'BackgroundColor') : '' }, borders(style), { hidden, name }));
        for (const c of kids(kid(n, 'ReportItems'))) visit(c, x, y, g);
        break;
      }
      case 'Line': case 'Image':
        out.items.push(Object.assign({ kind: n.localName === 'Line' ? 'line' : 'image' }, base, { bg: style ? txt(style, 'BackgroundColor') : '' }, borders(style), { hidden, name }));
        break;
      case 'Tablix': {
        const body = kid(n, 'TablixBody');
        out.tables[name] = kids(kid(body, 'TablixColumns')).map((c) => +num(txt(c, 'Width')).toFixed(5));
        out.tables[name + '_rows'] = kids(kid(body, 'TablixRows')).map((r) => +num(txt(r, 'Height')).toFixed(5));
        out.items.push(Object.assign({ kind: 'table' }, base, { hidden, name }));
        break;
      }
      case 'Textbox': {
        const para = kid(kid(n, 'Paragraphs'), 'Paragraph');
        const runs = kids(kid(para, 'TextRuns'));
        const run = runs[0], rs = run ? kid(run, 'Style') : null;
        const value = runs.map((r) => { const v = kid(r, 'Value'); return v ? v.textContent : ''; }).join('').trim();
        const ps = kid(para, 'Style');
        const sv = (t, d) => (rs && kid(rs, t)) ? txt(rs, t) : d;
        const pad = ['PaddingLeft', 'PaddingTop', 'PaddingRight', 'PaddingBottom'].map((t) => style && kid(style, t) ? num(txt(style, t)) : 0);
        out.items.push(Object.assign({ kind: 'text' }, base, {
          value, size: num(sv('FontSize', '10pt')), bold: sv('FontWeight', '') === 'Bold', family: sv('FontFamily', 'Arial'),
          align: (ps && txt(ps, 'TextAlign')) || 'Left', valign: (style && txt(style, 'VerticalAlign')) || 'Top',
          bg: style ? txt(style, 'BackgroundColor') : '', color: sv('Color', 'Black'),
        }, borders(style), { pad, vertical: !!(style && /Rotate|Vertical/.test(txt(style, 'WritingMode'))), hidden, name }));
        break;
      }
    }
  };
  const body = kid(root, 'Body');
  for (const c of kids(kid(body, 'ReportItems'))) visit(c, 0, 0, '');
  const footer = kid(kid(root, 'Page'), 'PageFooter');
  if (footer) for (const c of kids(kid(footer, 'ReportItems'))) visit(c, 0, 0, 'FOOTER');
  return out;
}
module.exports = { parse };
