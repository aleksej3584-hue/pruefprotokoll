// Modernes Layout „Verteiler Prüfung“ (VPModern.swift)
const Core = require('../../shared/core');
const { VP } = Core;
const S = Core.S;

const W = 8.268 * 72, H = 11.693 * 72;
const L = 50, TOP = 122, BOT = 58, CW = W - 2 * L;
const ink = [0.12, 0.14, 0.17], muted = [0.42, 0.45, 0.5], accent = [0.97, 0.77, 0.0], soft = [0.962, 0.966, 0.973],
  line = [0.87, 0.88, 0.9], green = [0.13, 0.58, 0.32], red = [0.83, 0.18, 0.16], grey = [0.5, 0.53, 0.58], white = [1, 1, 1];
const alpha = (c, a) => [c[0], c[1], c[2], a];

function firmBlock() {
  const f = [S('an.firma'), S('an.anschrift'), S('an.plzort')].filter((x) => x);
  return f; // Firma aus den Einstellungen (Auftragnehmer)
}

function write(v, customer, deps) {
  const kit = deps.kit;
  const f = (s, b = false) => kit.calibri(s, b);
  const t = (s, font, x, y, o = {}) => () => kit.text(s, font, x, y, { w: o.w == null ? 500 : o.w, color: o.c || ink });
  const box = (x, y, w, h, fill, radius = 7, stroke = null, lw = 0.7) => () => kit.roundRect(x, y, w, h, radius, fill, stroke, lw);
  const hline = (x, y, w, c = line, lw = 0.6) => () => kit.line(x, y, x + w, y, c, lw);
  const chip = (s, x, y, on, c) => {
    const font = f(8.5, on), w = kit.width(s, font) + 14;
    return { ops: [box(x, y, w, 15, on ? c : null, 7.5, on ? null : line), t(s, font, x + 7, y + 1.6, { w, c: on ? white : [0.62, 0.62, 0.62] })], w };
  };
  const doc = { pages: [[]], y: TOP };
  doc.newPage = () => { doc.pages.push([]); doc.y = TOP; };
  doc.ensure = (h) => { if (doc.y + h > H - BOT - 14) doc.newPage(); };
  doc.add = (op) => { if (Array.isArray(op)) doc.pages[doc.pages.length - 1].push(...op); else doc.pages[doc.pages.length - 1].push(op); };

  const val = (k) => VP.value(v, k, customer);
  const raw = (k) => v.props[VP.key(k)] || '';
  const dash = (s) => (s ? s : '–');
  const res = VP.result(v), ok = res === 'io';
  const items = VP.items;
  const nIO = items.filter((i) => raw(i.key) === 'i.O.').length;
  const nNIO = items.filter((i) => raw(i.key) === 'n.i.O.').length;
  const nNV = items.filter((i) => raw(i.key) === 'n.v.').length;
  const erst = val('art') === 'erst';

  // ---------- Seite 1
  doc.add(t('PRÜFPROTOKOLL', f(9, true), L, doc.y, { c: muted }));
  doc.add(t('Verteiler Prüfung', f(28, true), L, doc.y + 12));
  doc.add(box(L, doc.y + 52, 46, 4, accent, 2));
  doc.add(t(erst ? 'nach DIN VDE 0100-600 · Erstprüfung' : 'nach DIN VDE 0105-100 · Wiederholungsprüfung', f(11), L, doc.y + 63, { c: muted }));
  const bw = 170, bx = L + CW - bw, by = doc.y + 8, rc = ok ? green : red;
  doc.add(box(bx, by, bw, 62, alpha(rc, 0.09), 10, alpha(rc, 0.35)));
  doc.add(t('ERGEBNIS', f(8, true), bx + 14, by + 10, { c: rc }));
  doc.add(t(ok ? 'in Ordnung' : 'nicht in Ordnung', f(16, true), bx + 14, by + 24, { w: bw - 20, c: rc }));
  doc.y += 100;

  const card = (title, rows, x, y, w, labelW = 70) => {
    let h = 30; const rowOps = [];
    for (const [k, s] of rows) {
      const vh = Math.max(15, kit.height(dash(s), f(10.5, !k), w - 24 - labelW));
      if (k) rowOps.push(t(k, f(9), x + 12, y + h + 1.5, { w: labelW, c: muted }));
      rowOps.push(t(dash(s), f(10.5, !k), x + 12 + (k ? labelW : 0), y + h, { w: w - 24 - (k ? labelW : 0) }));
      h += vh + 5;
    }
    h += 6;
    doc.add(box(x, y, w, h, soft, 9));
    doc.add(box(x, y + 12, 3, 12, accent, 1.5));
    doc.add(t(title.toUpperCase(), f(8.5, true), x + 12, y + 12, { w, c: muted }));
    doc.add(rowOps);
    return h;
  };
  const gap = 12, cw2 = (CW - gap) / 2;
  const objekt = val('objekt').split('\n');
  const h1 = card('Objekt', objekt.map((o) => ['', o]), L, doc.y, cw2);
  const h2 = card('Verteiler', [['', val('uv')]], L + cw2 + gap, doc.y, cw2);
  doc.y += Math.max(h1, h2) + gap;
  const h3 = card('Absicherung des Verteilers', [['Ort', val('abs_ort')], ['Leitung', val('abs_leitung')], ['F Nr.', val('abs_fnr')], ['Sicherung', val('abs_sicherung')]], L, doc.y, cw2);
  const rt = raw('raumtemp');
  const h4 = card('Prüfung', [['Datum', val('datum')], ['Prüfer', val('pruefer')], ['Raumtemp.', rt ? rt + ' °C' : ''],
    ['Zähler', [val('zaehler_nr'), val('zaehler_stand')].map(dash).join('  ·  Stand ')]], L + cw2 + gap, doc.y, cw2);
  doc.y += Math.max(h3, h4) + gap;
  const anl = [['Anlass', val('anlass')], ['Netz', [val('netz'), val('spannung')].filter((x) => x).join('  ·  ')], ['Auftraggeber', val('auftraggeber')]];
  if (val('betreiber') !== val('auftraggeber')) anl.push(['Betreiber', val('betreiber')]);
  if (val('anlass') === 'Erstprüfung' || raw('errichter')) anl.push(['Errichter', val('errichter')]);
  const mg = [['Gerät', val('geraet')], ['Kalibr. bis', val('kalibrierung')]];
  if (raw('geraet2')) mg.push(['Gerät 2', raw('geraet2')], ['Kalibr. bis', raw('kalibrierung2')]);
  const h5 = card('Anlage und Auftrag', anl, L, doc.y, cw2);
  const h6 = card('Messgeräte', mg, L + cw2 + gap, doc.y, cw2);
  doc.y += Math.max(h5, h6) + gap;

  const tw = (CW - 3 * gap) / 4;
  [[String(items.length), 'Prüfpunkte', ink], [String(nIO), 'i.O.', green], [String(nNIO), 'n.i.O.', red], [String(nNV), 'n.v.', grey]].forEach((tl, i) => {
    const x = L + i * (tw + gap);
    doc.add(box(x, doc.y, tw, 40, null, 9, line));
    doc.add(t(tl[0], f(18, true), x + 14, doc.y + 9, { w: tw, c: tl[2] }));
    doc.add(t(tl[1], f(9), x + 14 + kit.width(tl[0], f(18, true)) + 8, doc.y + 17, { w: tw, c: muted }));
  });
  doc.y += 40 + gap;

  const mh = 54;
  doc.add(box(L, doc.y, CW, mh, soft, 9));
  doc.add(box(L, doc.y + 12, 3, 12, accent, 1.5));
  doc.add(t('STROMBELASTUNG ZULEITUNG  ·  ERDUNGSWIDERSTAND', f(8.5, true), L + 12, doc.y + 12, { c: muted }));
  const cwM = (CW - 24) / 6;
  ['L1', 'L2', 'L3', 'N', 'PE'].forEach((l, i) => {
    const x = L + 12 + i * cwM;
    doc.add(t(l, f(9), x, doc.y + 30, { c: muted }));
    const s = raw('strom_' + l);
    doc.add(t(s ? s + ' A' : '–', f(12, true), x + kit.width(l, f(9)) + 5, doc.y + 28));
  });
  const e = val('erdung');
  doc.add(t('RE', f(9), L + 12 + 5 * cwM, doc.y + 30, { c: muted }));
  doc.add(t(e ? e + ' ' + val('erdung_einheit') : '–', f(12, true), L + 12 + 5 * cwM + 18, doc.y + 28));
  doc.y += mh + gap;

  const bem = raw('bemerkungen');
  if (bem) {
    const bh = kit.height(bem, f(10.5), CW - 28) + 40;
    doc.add(box(L, doc.y, CW, bh, null, 9, line));
    doc.add(box(L, doc.y + 12, 3, 12, ok ? accent : red, 1.5));
    doc.add(t('BEMERKUNGEN', f(8.5, true), L + 12, doc.y + 12, { c: muted }));
    doc.add(t(bem, f(10.5), L + 14, doc.y + 30, { w: CW - 28 }));
    doc.y += bh + gap;
  }
  const ly = Math.max(H - BOT - 40, doc.y + 4);
  if (ly + 22 <= H - BOT) {
    doc.add(hline(L, ly, CW));
    doc.add(t('i.O. = in Ordnung  ·  n.i.O. = nicht in Ordnung  ·  n.v. = nicht vorhanden  ·  H = Hinweis  ·  M = Mangel  ·  W = wesentlicher Mangel  ·  B = Bild Nr.',
      f(8), L, ly + 8, { w: CW, c: muted }));
  }

  // ---------- Prüfpunkte
  doc.newPage();
  const colL = 200, colS = 128;
  for (const sec of VP.sections) {
    doc.ensure(70);
    doc.add(box(L, doc.y, 22, 22, ink, 6));
    doc.add(t(String(sec.number), f(11, true), L + (sec.number === 1 ? 8.5 : 7.5), doc.y + 3.5, { c: white }));
    doc.add(t(sec.title, f(14, true), L + 32, doc.y + 2, { w: CW }));
    const secN = sec.items.filter((i) => raw(i.key) === 'n.i.O.').length;
    const st = secN === 0 ? 'alles in Ordnung' : `${secN} × n.i.O.`;
    doc.add(t(st, f(9, true), L + CW - kit.width(st, f(9, true)), doc.y + 7, { c: secN === 0 ? green : red }));
    doc.y += 30;
    doc.add(t('PRÜFPUNKT', f(7.5, true), L + 10, doc.y, { c: muted }));
    doc.add(t('BEFUND', f(7.5, true), L + colL, doc.y, { c: muted }));
    doc.add(t('BEMERKUNG / WERT', f(7.5, true), L + colL + colS, doc.y, { c: muted }));
    doc.y += 13;
    sec.items.forEach((it, i) => {
      const state = raw(it.key);
      const name = it.lines[0], sub = it.lines.length > 1 ? it.lines[1] : '';
      let note;
      if (it.unit) {
        const w = raw(it.key + '.wert');
        note = [w ? `${w} ${it.unit}` : '', raw(it.key + '.bem')].filter((x) => x).join('  ·  ');
      } else note = raw(it.key + '.bem');
      const refs = VP.photoRefs(v, it.key);
      if (refs) note = [note, 'Bild ' + refs].filter((x) => x).join('  ·  ');
      const noteW = CW - colL - colS - 10;
      const rh = Math.max(sub ? 34 : 24, kit.height(note, f(9.5), noteW) + 12);
      doc.ensure(rh);
      if (i % 2 === 0) doc.add(box(L, doc.y, CW, rh, soft, 5));
      if (state === 'n.i.O.') doc.add(box(L, doc.y + 4, 2.5, rh - 8, red, 1.2));
      doc.add(t(name, f(10.5), L + 10, doc.y + 5, { w: colL - 14 }));
      if (sub) doc.add(t(sub, f(8.5), L + 10, doc.y + 19, { w: colL - 14, c: muted }));
      let cx = L + colL;
      const opts = [['i.O.', green], ['n.i.O.', red]].concat(it.nv ? [['n.v.', grey]] : []);
      for (const [o, c] of opts) { const ch = chip(o, cx, doc.y + (rh - 15) / 2, state === o, c); doc.add(ch.ops); cx += ch.w + 4; }
      if (it.unit && !note && state !== 'n.v.') note = '– ' + it.unit;
      doc.add(t(note, f(9.5, !!it.unit), L + colL + colS, doc.y + 6, { w: noteW, c: note.startsWith('–') ? muted : ink }));
      doc.y += rh;
    });
    doc.y += 18;
  }

  // ---------- RCD
  const rcs = VP.rcds(v);
  if (rcs.length) {
    doc.ensure(90);
    doc.add(box(L, doc.y, 22, 22, ink, 6));
    doc.add(t('FI', f(9.5, true), L + 5, doc.y + 4.5, { c: white }));
    doc.add(t('RCD-Prüfung', f(14, true), L + 32, doc.y + 2, { w: CW })); doc.y += 32;
    const hdr = ['RCD', 'Typ', 'In', 'IΔN', 'IΔ (Auslösestrom)', 'tA (Auslösezeit)', 'UB'];
    const wts = [1.2, 0.7, 0.8, 0.8, 1.4, 1.4, 0.8], twt = wts.reduce((a, b) => a + b, 0);
    const rowT = (cells, bold, y) => {
      let x = L + 10;
      cells.forEach((c, i) => {
        const w = (CW - 20) * wts[i] / twt;
        doc.add(t(bold ? c.toUpperCase() : c, f(bold ? 7.5 : 10, bold || i === 0), x, y, { w, c: bold ? muted : ink }));
        x += w;
      });
    };
    rowT(hdr, true, doc.y); doc.y += 14;
    rcs.forEach((r, i) => {
      doc.ensure(24);
      if (i % 2 === 0) doc.add(box(L, doc.y, CW, 24, soft, 5));
      rowT(r, false, doc.y + 6); doc.y += 24;
    });
    doc.y += 18;
  }

  // ---------- Mängel
  const defs = VP.defects(v);
  if (defs.length) {
    doc.ensure(90);
    doc.add(box(L, doc.y, 22, 22, red, 6));
    doc.add(t('!', f(11, true), L + 9, doc.y + 3.5, { c: white }));
    doc.add(t('Mängelliste', f(14, true), L + 32, doc.y + 2, { w: CW }));
    const cnt = `${defs.length} Mängel`;
    doc.add(t(cnt, f(9, true), L + CW - kit.width(cnt, f(9, true)), doc.y + 7, { c: red }));
    doc.y += 30;
    const cN = 26, cS = 34, cT = 200, mW = CW - cN - cS - cT - 14;
    doc.add(t('NR.', f(7.5, true), L + 8, doc.y, { c: muted }));
    doc.add(t('STUFE', f(7.5, true), L + cN, doc.y, { c: muted }));
    doc.add(t('MANGEL', f(7.5, true), L + cN + cS + 6, doc.y, { c: muted }));
    doc.add(t('MASSNAHME ZUR BESEITIGUNG', f(7.5, true), L + cN + cS + cT + 10, doc.y, { c: muted }));
    doc.y += 13;
    defs.forEach((dd, i) => {
      const st = VP.stufe(v, dd);
      const title = dd.title + (dd.refs ? '  ·  Bild ' + dd.refs : '');
      const meas = VP.measure(v, dd);
      const th = kit.height(title, f(10, true), cT - 4);
      const rh = Math.max(th + (dd.detail ? kit.height(dd.detail, f(9), cT - 4) : 0), kit.height(meas, f(9.5), mW)) + 14;
      doc.ensure(rh);
      if (i % 2 === 0) doc.add(box(L, doc.y, CW, rh, soft, 5));
      const sc = st === 'W' ? red : st === 'H' ? grey : [0.85, 0.5, 0.1];
      doc.add(t(String(i + 1), f(10, true), L + 8, doc.y + 7));
      doc.add(chip(st, L + cN, doc.y + 6, true, sc).ops);
      doc.add(t(title, f(10, true), L + cN + cS + 6, doc.y + 7, { w: cT - 4 }));
      if (dd.detail) doc.add(t(dd.detail, f(9), L + cN + cS + 6, doc.y + 7 + th, { w: cT - 4, c: muted }));
      doc.add(t(meas, f(9.5), L + cN + cS + cT + 10, doc.y + 7, { w: mW }));
      doc.y += rh;
    });
    doc.add(t('H = Hinweis  ·  M = Mangel  ·  W = wesentlicher Mangel (Gefahr, sofort beseitigen)', f(8), L, doc.y + 6, { w: CW, c: muted }));
    doc.y += 30;
  }

  // ---------- Abschluss
  doc.ensure(260);
  doc.add(box(L, doc.y, CW, 46, soft, 9));
  doc.add(box(L, doc.y + 12, 3, 12, accent, 1.5));
  doc.add(t('NÄCHSTE PRÜFUNG', f(8.5, true), L + 12, doc.y + 12, { c: muted }));
  doc.add(t(`Empfohlene Frist ${val('frist')} Monate`, f(10), L + 12, doc.y + 26));
  const np = val('naechste') || '–';
  doc.add(t(np, f(16, true), L + CW - 14 - kit.width(np, f(16, true)), doc.y + 13));
  doc.y += 46 + 18;
  doc.add(box(L, doc.y, 22, 22, ink, 6));
  doc.add(t('✓', f(11, true), L + 6, doc.y + 3.5, { c: white }));
  doc.add(t('Ergebnis und Unterschrift', f(14, true), L + 32, doc.y + 2, { w: CW }));
  doc.y += 34;
  const y0 = doc.y, block = firmBlock(), boxH = 150;
  doc.add(box(L, y0, cw2, boxH, alpha(rc, 0.07), 10, alpha(rc, 0.3)));
  doc.add(t('ERGEBNIS DER GEPRÜFTEN ANLAGE', f(8.5, true), L + 14, y0 + 14, { w: cw2, c: rc }));
  const c1 = chip('in Ordnung', L + 14, y0 + 38, ok, green);
  const c2 = chip('nicht in Ordnung', L + 14 + c1.w + 6, y0 + 38, !ok, red);
  doc.add(c1.ops); doc.add(c2.ops);
  const txt = ok ? 'Die Anlage ist bei der Prüfung ohne Mängel befunden worden.'
    : `Bei der Prüfung wurden ${nNIO} Punkte als nicht in Ordnung festgestellt. Einstufung und Maßnahmen siehe Mängelliste.`;
  doc.add(t(txt, f(10), L + 14, y0 + 64, { w: cw2 - 28 }));
  const rx = L + cw2 + gap;
  doc.add(box(rx, y0, cw2, boxH, soft, 10));
  block.forEach((l, i) => doc.add(t(l, f(i === 0 ? 11 : 10, i === 0), rx + 14, y0 + 14 + i * 15, { w: cw2 - 28, c: i === 0 ? ink : muted })));
  doc.add(t('Prüfer', f(8.5), rx + 14, y0 + 68, { c: muted }));
  doc.add(t(val('pruefer'), f(11, true), rx + 14, y0 + 80, { w: cw2 - 28 }));
  doc.add(hline(rx + 14, y0 + boxH - 26, cw2 - 28, ink, 0.6));
  doc.add(t('Datum, Unterschrift', f(8.5), rx + 14, y0 + boxH - 22, { c: muted }));
  doc.y = y0 + boxH + 16;

  // ---------- Bilder
  const bilder = VP.photos(v);
  if (bilder.length) {
    doc.newPage();
    doc.add(box(L, doc.y, 22, 22, accent, 6));
    doc.add(t('B', f(11, true), L + 7, doc.y + 3.5));
    doc.add(t('Bilder', f(14, true), L + 32, doc.y + 2, { w: CW })); doc.y += 34;
    const gapB = 14, cellW = (CW - gapB) / 2, imgH = 250, capF = f(9, true);
    const imgs = bilder.map((b, i) => { const p = deps.imageFile(b.image); const im = p ? deps.image(p) : null; return im ? [i, b, im] : null; }).filter(Boolean);
    let k = 0;
    while (k < imgs.length) {
      const pair = imgs.slice(k, k + 2); k += pair.length;
      const caps = pair.map(([i, b]) => 'B' + (i + 1) + (VP.photoCaption(b) ? '  ·  ' + VP.photoCaption(b) : ''));
      const capH = Math.max(12, ...caps.map((c) => kit.height(c, capF, cellW - 4)));
      doc.ensure(imgH + 20 + capH + 8);
      const yy = doc.y;
      pair.forEach(([, , img], j) => {
        const x = L + j * (cellW + gapB);
        doc.add(box(x, yy, cellW, imgH + 12, soft, 8, line));
        const sc = Math.min((cellW - 12) / img.width, imgH / img.height);
        const w = img.width * sc, h = img.height * sc;
        doc.add(() => kit.image(img, x + (cellW - w) / 2, yy + 6 + (imgH - h) / 2, w, h));
        doc.add(t(caps[j], capF, x + 2, yy + imgH + 18, { w: cellW - 4 }));
      });
      doc.y = yy + imgH + 18 + capH + 16;
    }
  }

  // ---------- Ausgabe
  const total = doc.pages.length;
  const hp = deps.briefkopf(), head = hp ? deps.image(hp) : null;
  doc.pages.forEach((ops, i) => {
    kit.doc.addPage({ size: [W, H], margin: 0 });
    if (head) { const hw = CW + 20, hh = hw * head.height / head.width; kit.image(head, (W - hw) / 2, 18, hw, hh); }
    for (const op of ops) op();
    const fy = H - BOT + 14;
    hline(L, fy, CW)();
    box(L, fy - 1, 30, 2, accent, 1)();
    t(`Verteiler Prüfung  ·  ${val('uv')}  ·  ${val('datum')}`, f(8), L, fy + 6, { w: CW, c: muted })();
    const p = `Seite ${i + 1} von ${total}`;
    t(p, f(8, true), L + CW - kit.width(p, f(8, true)), fy + 6)();
  });
}

module.exports = { write, firmBlock };
