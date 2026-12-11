// Barcodeliste (Code 39) wie BarcodeList in Barcode.swift
const Core = require('../../shared/core');

const table = {
  0: 'nnnwwnwnn', 1: 'wnnwnnnnw', 2: 'nnwwnnnnw', 3: 'wnwwnnnnn', 4: 'nnnwwnnnw', 5: 'wnnwwnnnn', 6: 'nnwwwnnnn',
  7: 'nnnwnnwnw', 8: 'wnnwnnwnn', 9: 'nnwwnnwnn', A: 'wnnnnwnnw', B: 'nnwnnwnnw', C: 'wnwnnwnnn', D: 'nnnnwwnnw',
  E: 'wnnnwwnnn', F: 'nnwnwwnnn', G: 'nnnnnwwnw', H: 'wnnnnwwnn', I: 'nnwnnwwnn', J: 'nnnnwwwnn', K: 'wnnnnnnww',
  L: 'nnwnnnnww', M: 'wnwnnnnwn', N: 'nnnnwnnww', O: 'wnnnwnnwn', P: 'nnwnwnnwn', Q: 'nnnnnnwww', R: 'wnnnnnwwn',
  S: 'nnwnnnwwn', T: 'nnnnwnwwn', U: 'wwnnnnnnw', V: 'nwwnnnnnw', W: 'wwwnnnnnn', X: 'nwnnwnnnw', Y: 'wwnnwnnnn',
  Z: 'nwwnwnnnn', '-': 'nwnnnnwnw', '.': 'wwnnnnwnn', ' ': 'nwwnnnwnn', '*': 'nwnnwnwnn', $: 'nwnwnwnnn',
  '/': 'nwnwnnnwn', '+': 'nwnnnwnwn', '%': 'nnnwnwnwn',
};
function pattern(text) {
  const s = '*' + [...text.toUpperCase()].filter((c) => table[c] && c !== '*').join('') + '*';
  const out = [];
  [...s].forEach((c, ci) => {
    [...table[c]].forEach((e, i) => out.push([i % 2 === 0, e === 'w' ? 3 : 1]));
    if (ci < s.length - 1) out.push([false, 1]);
  });
  return out;
}
function draw(doc, text, x0, y, w, h) {
  const p = pattern(text), units = p.reduce((a, b) => a + b[1], 0), mod = w / units;
  let x = x0;
  doc.save().fillColor('black');
  for (const [black, u] of p) { const bw = u * mod; if (black) doc.rect(x, y, bw, h).fill(); x += bw; }
  doc.restore();
}

function write(customer, kit) {
  const doc = kit.doc, inch = 72;
  const cols = [0.43307, 0.59055, 0.90551, 1.49606, 1.37795, 2.96317].map((x) => x * inch);
  const headers = ['Nr.', 'Art', 'Identnummer', 'Objekt', 'Text', 'Barcode'];
  const nodes = customer.props['etc.synthetic'] === '1' ? customer.children.flatMap(Core.allNodes) : Core.allNodes(customer);
  const rows = nodes.map((n, i) => [String(i + 1), Core.kindName(n), Core.ident(n), n.name,
    n.props.bemerkung != null ? n.props.bemerkung : (n.props.ort || ''), Core.ident(n)]);
  const W = 595.3, H = 841.9, tw = cols.reduce((a, b) => a + b, 0), left = (W - tw) / 2;
  const headH = 0.24997 * inch, rowH = 0.3937 * inch, top = 70, bottom = H - 50;
  const perPage = Math.floor((bottom - top - headH) / rowH);
  const pages = Math.max(1, Math.ceil(rows.length / perPage));
  const font = (s, b = false) => kit.calibri(s, b);
  const text = (s, x, y, w, h, f, align) => {
    let str = s || '';
    const avail = w - 6;
    if (kit.width(str, f) > avail) { while (str && kit.width(str + '…', f) > avail) str = str.slice(0, -1); str += '…'; }
    const lh = kit.lineHeight(f);
    kit.text(str, f, x + 3, y + h / 2 - lh / 2, { w: avail, align, wrap: false, color: [0, 0, 0] });
  };
  for (let page = 0; page < pages; page++) {
    doc.addPage({ size: [W, H], margin: 0 });
    text(`Barcodeliste – ${customer.name}`, left, 30, 400, 24, font(16, true));
    let y = top, x = left;
    cols.forEach((w, i) => {
      kit.fillRect(x, y, w, headH, [0.92, 0.92, 0.92]); kit.strokeRect(x, y, w, headH, [0.5, 0.5, 0.5], 0.5);
      text(headers[i], x, y, w, headH, font(8, true)); x += w;
    });
    y += headH;
    for (const row of rows.slice(page * perPage, (page + 1) * perPage)) {
      x = left;
      cols.forEach((w, i) => {
        kit.strokeRect(x, y, w, rowH, [0.5, 0.5, 0.5], 0.5);
        if (i === 5) draw(doc, row[5], x + 6, y + 5, w - 12, rowH - 10); else text(row[i], x, y, w, rowH, font(8));
        x += w;
      });
      y += rowH;
    }
    text(`Seite ${page + 1} von ${pages}`, left, H - 35, tw, 14, font(8), 'right');
  }
}
module.exports = { write, pattern };
