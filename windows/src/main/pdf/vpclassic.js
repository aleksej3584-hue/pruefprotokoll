// Klassisches Layout „Verteiler Prüfung“ im Stil der Vorlage (VPReport in VerteilerPruefung.swift)
const Core = require('../../shared/core');
const { VP } = Core;
const S = Core.S;

const inch = 72;
const pageW = 8.268 * 72, pageH = 11.693 * 72;
const left = 0.9847 * 72, right = 0.3937 * 72;
const TOP = 168, bottom = 0.6694 * 72;
const contentW = pageW - left - right;
const box = (c) => (c ? '☒' : '☐');

function write(v, customer, deps) {
  const kit = deps.kit;
  const font = (s, bold = false, light = false) => kit.calibri(s, bold, light);
  const p = v.props;
  const val = (k) => VP.value(v, k, customer);
  const raw = (k) => p[VP.key(k)] || '';
  const dash = (s) => (s ? s : '-');
  const width = (s, f) => kit.width(s, f);
  const height = (s, f, w) => (s ? kit.height(s, f, w) : kit.lineHeight(f));
  const text = (s, f, x, y, w = 400) => () => kit.text(s, f, x, y, { w, color: [0, 0, 0] });
  const under = (s, f, x, y, minW = 0) => {
    const w = Math.max(minW, width(s, f) + 4);
    return () => {
      kit.text(s, f, x + 2, y, { w: 1000, color: [0, 0, 0] });
      const m = kit.metrics(f), ly = y + m.asc + m.desc + 1;
      kit.line(x, ly, x + w, ly, [0, 0, 0], 0.9);
    };
  };
  const fit = (img, bx, by, bw, bh) => {
    const s = Math.min(bw / img.width, bh / img.height), w = img.width * s, h = img.height * s;
    return { x: bx + bw / 2 - w / 2, y: by, w, h };
  };

  const doc = { pages: [[]], y: TOP };
  doc.newPage = () => { doc.pages.push([]); doc.y = TOP; };
  doc.ensure = (h) => { if (doc.y + h > pageH - bottom - 20) doc.newPage(); };
  doc.add = (op) => doc.pages[doc.pages.length - 1].push(op);
  const plain = new Set();
  const f14 = font(14), f14b = font(14, true), f12b = font(12, true), f16b = font(16, true);
  const lh = 17;

  // ---------- Seite 1
  const title = 'Verteiler Prüfung', tf = font(48);
  doc.add(text(title, tf, (pageW - width(title, tf)) / 2 + 8, doc.y - 14, 500));
  doc.y += 78;
  const labelBlock = (label, value) => {
    doc.add(text(label, f14b, left, doc.y)); doc.y += lh;
    const h = Math.max(lh, height(value, f14, contentW));
    doc.add(text(value, f14, left, doc.y, contentW)); doc.y += h + 18;
  };
  labelBlock('Objekt:', val('objekt'));
  labelBlock('UV Nr./Verteiler Ort:', val('uv'));
  doc.add(text('Absicherung des Verteilers:', f14b, left, doc.y)); doc.y += lh;
  for (const [l, k] of [['Ort:', 'abs_ort'], ['Leitung:', 'abs_leitung'], ['F Nr.', 'abs_fnr'], ['Sicherung:', 'abs_sicherung']]) {
    doc.add(text(l, f14, left, doc.y));
    doc.add(text(dash(val(k)), f14, left + 0.9847 * inch, doc.y, contentW - inch)); doc.y += lh;
  }
  doc.y += 18;
  doc.add(text(`Prüfung am:  ${val('datum')}`, f14b, left, doc.y));
  doc.add(text(`Prüfer: ${val('pruefer')}`, f14b, left + 3.7409 * inch, doc.y, 250)); doc.y += lh + 17;
  doc.add(text('Prüfung nach:', f14, left, doc.y)); doc.y += lh + 1;
  const art = val('art');
  doc.add(text(`${box(art === 'erst')} DIN VDE 0100-600 Erstprüfung`, f14, left, doc.y)); doc.y += lh + 1;
  doc.add(text(`${box(art !== 'erst')} DIN VDE 0105-100 Wiederholungsprüfung`, f14, left, doc.y)); doc.y += lh * 3;
  const rt = raw('raumtemp'), rtl = 'Raum-Temperatur: ';
  doc.add(text(rtl, f14, left, doc.y));
  doc.add(under(rt ? rt + '°C' : '', f14, left + width(rtl, f14), doc.y, 30)); doc.y += lh + 2;
  const zl = 'Zähler Nr. ', zs = 'Zähler Stand ';
  doc.add(text(zl, f14, left, doc.y));
  const zx = left + width(zl, f14);
  doc.add(under(dash(val('zaehler_nr')), font(11), zx, doc.y + 3, 78));
  doc.add(text(zs, f14, zx + 84, doc.y));
  doc.add(under(dash(val('zaehler_stand')), font(11), zx + 84 + width(zs, f14), doc.y + 3, 78));
  doc.y += lh + 16;

  const g12 = font(12), lw = 1.8 * inch;
  const info = (l, s) => {
    if (!s) return;
    doc.add(text(l, g12, left, doc.y));
    const h = Math.max(15, height(s, g12, contentW - lw));
    doc.add(text(s, g12, left + lw, doc.y, contentW - lw)); doc.y += h + 1;
  };
  info('Prüfanlass:', val('anlass'));
  info('Netzform / Spannung:', [val('netz'), val('spannung')].filter((x) => x).join('   '));
  info('Auftraggeber:', val('auftraggeber'));
  if (val('betreiber') !== val('auftraggeber')) info('Betreiber:', val('betreiber'));
  if (val('anlass') === 'Erstprüfung' || raw('errichter')) info('Errichter:', val('errichter'));
  const geraet = (g, k) => (g ? g + (k ? `  (kalibriert bis ${k})` : '') : '');
  info('Messgerät:', geraet(val('geraet'), val('kalibrierung')));
  info('Messgerät 2:', geraet(raw('geraet2'), raw('kalibrierung2')));

  // ---------- Seite 2 ff.: Prüfpunkte
  doc.newPage();
  doc.add(text('Abkürzungen:', f14, left, doc.y)); doc.y += lh + 8;
  doc.add(text('i.O.= in Ordnung', f12b, left, doc.y));
  doc.add(text('n.i.O.= nicht in Ordnung', f12b, left + 1.55 * inch, doc.y));
  doc.add(text('n.v.= nicht vorhanden', f12b, left + 3.6 * inch, doc.y)); doc.y += lh + 3;
  doc.add(text('H= Hinweis', f12b, left, doc.y));
  doc.add(text('M= Mangel', f12b, left + 1.1 * inch, doc.y));
  doc.add(text('W= wesentlicher Mangel', f12b, left + 2.3 * inch, doc.y));
  doc.add(text('B= Bild Nr.', f12b, left + 4.6 * inch, doc.y)); doc.y += lh + 30;

  const bulletX = left + 0.33 * inch, ind = left + 0.5 * inch, tabBox = left + 2.44 * inch, tabBem = left + 4.37 * inch;
  for (const sec of VP.sections) {
    if (sec.number === 3 || sec.number === 5) doc.newPage();
    const roomy = sec.number <= 2 || sec.number === 5;
    const step = roomy ? 27 : 18;
    doc.ensure(step * 3);
    doc.add(text(`${sec.number}. ${sec.title}`, f14b, left, doc.y)); doc.y += roomy ? 28 : 19;
    const bullet = (label) => {
      doc.add(text('▪', font(10), bulletX, doc.y + 3));
      doc.add(text(label, f14, ind, doc.y, 600));
    };
    for (const it of sec.items) {
      const state = raw(it.key);
      doc.ensure(step * it.lines.length);
      it.lines.forEach((ln, li) => {
        if (li === 0) bullet(ln); else doc.add(text(ln, f14, ind, doc.y, 600));
        if (li === it.lines.length - 1) {
          let boxes = `${box(state === 'i.O.')}i.O. ${box(state === 'n.i.O.')}n.i.O.`;
          if (it.nv) boxes += ` ${box(state === 'n.v.')}n.v.`;
          const bx = Math.max(tabBox, ind + width(ln, f14) + 8);
          doc.add(text(boxes, f14, bx, doc.y, 400));
          const rx = Math.max(tabBem, bx + width(boxes, f14) + 8), restW = left + contentW - rx;
          const refs = VP.photoRefs(v, it.key);
          if (it.kind === 'value') {
            const t = raw(it.key + '.wert'), unit = it.unit;
            doc.add(under(t ? `${t} ${unit}` : `       ${unit}`, f14, rx, doc.y, 60));
            const b = [raw(it.key + '.bem'), refs ? `(${refs})` : ''].filter((x) => x).join(' ');
            if (b) doc.add(text(b, font(11), rx + Math.max(66, width(`${t} ${unit}`, f14) + 10), doc.y + 2, restW - 70));
          } else if (it.kind === 'temperature') {
            const t = raw(it.key + '.wert');
            if (it.key === 'tempkabel') {
              doc.add(text('Temp.:', f14, rx, doc.y));
              doc.add(under(t ? `${t} °C` : '', f14, rx + width('Temp.:', f14), doc.y, 40));
            } else {
              doc.add(text(t ? `${t} °C` : '°C', f14, rx + 40, doc.y));
            }
          } else {
            doc.add(text('Bemerkung:', f14, rx, doc.y, restW));
            const b = [raw(it.key + '.bem'), refs ? `(${refs})` : ''].filter((x) => x).join(' ');
            if (b) {
              const bw = width('Bemerkung: ', f14), bf = font(11);
              doc.add(text(b, bf, rx + bw, doc.y + 2, restW - bw));
              doc.y += Math.max(0, height(b, bf, restW - bw) - lh + 2);
            }
          }
        }
        doc.y += li < it.lines.length - 1 ? (roomy ? 22 : 16) : step;
      });
    }
    if (sec.number === 3) {
      bullet('Erdungswiederstand');
      const e = val('erdung'), eu = val('erdung_einheit');
      doc.add(under(e ? `${e}  ${eu}` : `     ${eu}`, f14, tabBox, doc.y, 60)); doc.y += step;
      bullet('Strombelastung Zuleitung');
      const sx = Math.max(tabBox, ind + width('Strombelastung Zuleitung', f14) + 10);
      const s = (l, x) => {
        const a = raw('strom_' + l), lab = `${l}  ${a || '      '}`;
        doc.add(under(lab, f14, x, doc.y));
        doc.add(text('A', f14, x + width(lab, f14) + 8, doc.y));
      };
      s('L1', sx); s('L2', sx + 1.05 * inch); s('L3', sx + 2.1 * inch); doc.y += lh + 3;
      s('N', sx); s('PE', sx + 1.05 * inch); doc.y += lh;
    }
    doc.y += roomy ? 22 : 50;
  }

  // RCD-Werte
  const rc = VP.rcds(v);
  if (rc.length) {
    const hdr = ['RCD', 'Typ', 'In', 'IΔN', 'IΔ', 'tA', 'UB'];
    const cw = [1.3, 0.6, 0.8, 0.8, 0.9, 0.8, 0.8].map((x) => x * inch);
    doc.ensure(lh * 3);
    doc.add(text('RCD-Prüfung (Auslösewerte)', f14b, ind, doc.y)); doc.y += lh + 4;
    const row = (cells, f) => { let x = ind; cells.forEach((c, i) => { doc.add(text(c, f, x, doc.y, cw[i])); x += cw[i]; }); doc.y += 16; };
    row(hdr, font(11, true));
    for (const r of rc) { doc.ensure(16); row(r, font(11)); }
    doc.y += 14;
  }

  // Mängelliste
  const defs = VP.defects(v);
  if (defs.length) {
    doc.ensure(lh * 4);
    doc.add(text('Mängelliste:', f14b, ind, doc.y)); doc.y += lh + 6;
    const mw = left + contentW - ind;
    defs.forEach((dd, i) => {
      const head = `${i + 1}.  [${VP.stufe(v, dd)}]  ${dd.title}` + (dd.detail ? ` – ${dd.detail}` : '') + (dd.refs ? `  (${dd.refs})` : '');
      const meas = 'Maßnahme: ' + VP.measure(v, dd);
      const h = height(head, font(12), mw) + height(meas, font(11), mw - 24) + 8;
      doc.ensure(h);
      doc.add(text(head, font(12), ind, doc.y, mw)); doc.y += height(head, font(12), mw);
      doc.add(text(meas, font(11), ind + 24, doc.y, mw - 24)); doc.y += height(meas, font(11), mw - 24) + 8;
    });
    doc.y += 10;
  }

  // Nächste Prüfung
  doc.ensure(lh * 2);
  doc.add(text(`Empfohlene Frist bis zur nächsten Prüfung:  ${val('frist')} Monate`, f14, ind, doc.y)); doc.y += lh + 2;
  doc.add(text(`Nächste Prüfung:  ${val('naechste')}`, f14b, ind, doc.y)); doc.y += lh;

  // Bemerkungen
  doc.y += 20;
  const bem = raw('bemerkungen');
  const bh = bem ? height(bem, f14, left + contentW - ind) : 0;
  doc.ensure(bh + lh + 20);
  doc.add(text('Bemerkungen:', f14b, ind, doc.y)); doc.y += lh + 9;
  doc.add(text(bem, f14, ind, doc.y, left + contentW - ind)); doc.y += Math.max(lh, bh);

  // Ergebnis
  if (doc.y + 40 + 90 > pageH - bottom - 20 - 50 - 20) doc.newPage();
  doc.y = Math.max(doc.y + 40, doc.pages.length === 4 ? 520 : doc.y + 40);
  const res = VP.result(v);
  doc.add(text('Ergebnis der geprüften Anlage:', f16b, left, doc.y)); doc.y += 26;
  doc.add(text(box(res === 'io'), font(18), left, doc.y - 1));
  doc.add(text('in Ordnung', f16b, left + 24, doc.y)); doc.y += 28;
  doc.add(text(box(res === 'nio'), font(18), left, doc.y - 1));
  doc.add(text('nicht in Ordnung', f16b, left + 24, doc.y));

  // Unterschriftszeile
  const firma = [S('an.firma'), S('an.anschrift'), S('an.plzort')].filter((x) => x);
  const block = firma;
  const sy = pageH - bottom - 20 - 50;
  const f13 = font(13), f12 = font(12);
  const centered = (s, f, cx, y) => doc.add(text(s, f, cx - width(s, f) / 2, y, 300));
  centered('Prüfer:', f13, left + 44, sy);
  centered(val('pruefer'), f13, left + 44, sy + 17);
  doc.add(text('Unterschrift:', f13, left + 1.97 * inch, sy + 2));
  block.forEach((l, i) => centered(l, f12, left + 5.84 * inch, sy + i * 14.5));

  // ---------- Bilder
  const bilder = VP.photos(v).map((b, i) => {
    const fp = deps.imageFile(b.image), img = fp ? deps.image(fp) : null;
    return img ? [img, ['B' + (i + 1), VP.photoCaption(b)].filter((x) => x).join(': ')] : null;
  }).filter(Boolean);
  if (bilder.length) {
    const first = bilder[0];
    doc.newPage();
    const bt = 'Bilder', bf = font(48);
    doc.add(text(bt, bf, (pageW - width(bt, bf)) / 2 + 8, doc.y - 18, 300));
    const r = fit(first[0], left + 30, doc.y + 50, contentW - 60, pageH - bottom - 30 - (doc.y + 50));
    doc.add(() => kit.image(first[0], r.x, r.y, r.w, r.h));
    if (first[1]) doc.add(text(first[1], font(11), r.x, r.y + r.h + 4, r.w));
    const rest = bilder.slice(1);
    while (rest.length) {
      doc.newPage(); plain.add(doc.pages.length - 1);
      const chunk = rest.splice(0, 4);
      const m = 36, gap = 14, capH = 30;
      const cw = (pageW - 2 * m - gap) / 2, ch = (pageH - 2 * m - gap) / 2;
      chunk.forEach((b, i) => {
        const cx = m + (i % 2) * (cw + gap), cy = m + Math.floor(i / 2) * (ch + gap);
        const rr = fit(b[0], cx, cy, cw, ch - capH);
        doc.add(() => kit.image(b[0], rr.x, rr.y, rr.w, rr.h));
        if (b[1]) doc.add(text(b[1], font(9.5), rr.x, rr.y + rr.h + 3, Math.max(rr.w, 160)));
      });
    }
  }

  // ---------- Ausgabe
  const total = doc.pages.length;
  const hp = deps.briefkopf(), head = hp ? deps.image(hp) : null;
  doc.pages.forEach((ops, i) => {
    kit.doc.addPage({ size: [pageW, pageH], margin: 0 });
    if (!plain.has(i)) {
      if (head) { const hw = 566, hh = hw * head.height / head.width; kit.image(head, 14, 50, hw, hh); }
      kit.line(left - 1, 147, left + contentW, 147, [0, 0, 0], 0.5);
    }
    for (const op of ops) op();
    if (!plain.has(i)) {
      const fy = pageH - bottom + 4;
      kit.line(left - 1, fy, left + contentW, fy, [0, 0, 0], 0.5);
      text(`Seite ${i + 1} von ${total}`, font(11), left, fy + 2)();
      text(`Datum: ${val('datum')}`, font(11), left + 5.39 * inch, fy + 2)();
    }
  });
}

module.exports = { write };
