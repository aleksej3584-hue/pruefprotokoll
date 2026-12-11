// Prüfprotokoll VDE 0100 im Aufbau der ETC-Vorlagen (ETCReport.swift). Positionen in cm.
const Core = require('../../shared/core');
const ETC = require('../etc');
let L = null; // Layout aus der ETC-Vorlage, wird in render() geladen
const { Kit, imageInfo } = require('./text');
const { DeviceData, Checklist, Remarks, Eval, allNodes, measurementRows, etcValue } = Core;
const S = Core.S;

const cm = 72 / 2.54;
const pageW = 21.0, pageH = 29.7, footerH = 0.84979;
const contentBottom = 29.7 - 0.84979 - 0.2, topStart = 0.5;

const VARIANTS = {
  stromkreis: { get items() { return L.stkr; }, get columns() { return L.table1; } },
  betriebsmittel: { get items() { return L.bm; }, get columns() { return L.table1_bm; } },
};
function variantOf(name) { return name === 'GMC-I VDE0100 Stromkreis' || name === 'stromkreis' ? 'stromkreis' : 'betriebsmittel'; }

function LI(o) {
  return Object.assign({ kind: 'text', group: '', x: 0, y: 0, w: 0, h: 0, value: '', size: 10, bold: false, family: 'Arial', align: 'Left',
    valign: 'Top', bg: '', color: 'Black', border: [0, 0, 0, 0], borderColor: ['Black', 'Black', 'Black', 'Black'], pad: [0, 0, 0, 0],
    vertical: false, hidden: '', name: '' }, o);
}

function parameters(c, variant = 'betriebsmittel') {
  const p = c.props, s = (k) => p[k] || '';
  const P = {
    pruefprotokoll_text: 'Prüfprotokoll', ok: 'OK', nicht_ok: 'Nicht ok', ja: 'Ja', nein: 'Nein',
    UC_PA_BASE_Stammdaten: 'Stammdaten', UC_PA_BASE_Anlage: 'Anlage', 'UC_PA_BASE_Prüfung': 'Prüfung',
    UC_PA_BASE_Besichtigung: 'Besichtigung', UC_PA_BASE_Erprobung: 'Erprobung',
    UC_PA_BASE_Protokollierung: 'Protokollierung', UC_PA_VDE0100_Messwerte: 'Messwerte',
    UC_PA_VDE0100_DeviceReports: 'Dokumentationstexte', UC_PA_BASE_Bemerkungen: 'Bemerkungen',
    label_Stammdaten_ProtokollNR: 'Protokoll Nr.', label_Stammdaten_KundenNR: 'Kunden Nr.',
    label_Stammdaten_AuftragsNR: 'Auftrags Nr.', label_Stammdaten_Kunde_Name: 'Kunde',
    label_Stammdaten_Auftragnehmer_Name: 'Auftragnehmer', label_Stammdaten_Kunde_Beauftragter: 'Beauftragter',
    'label_Stammdaten_Auftragnehmer_Prüfer': 'Prüfer',
    label_Anlage_Anlage: 'Anlage', 'label_Anlage_Zählernummer': 'Zählernummer',
    'label_Anlage_Zählerstand': 'Zählerstand (kWh)', label_Anlage_Netz: 'Netzgrößen',
    label_Anlage_Netzform: 'Netzform', label_Anlage_EVU: 'VNB (EVU)',
    'label_Prüfung_Beginn': 'Beginn der Prüfung:', 'label_Prüfung_Ende': 'Ende der Prüfung:',
    'groupBox_Prüfung_Grund': 'Grund der Prüfung', 'groupBox_Prüfung_Durchgeführt_Nach': 'Durchgeführt nach:',
    'groupBox_Prüfung_Messgeräte': 'Verwendete Messgeräte nach EN 61557 / VDE 0413',
    'groupBox_Protokoll_Nächste_Prüfung': 'Nächste Prüfung', 'label_Protokoll_Prüfintervall': 'Prüfzyklus (Monate):',
    label_Protokoll_Termin_Instandsetzung: 'Mängel sind bis zum folgenden Termin instandzusetzen',
    label_Protoll_Bemerkung: 'Bemerkung:', groupBox_Protokoll_Unterschrift: 'Unterschrift',
    label_Protokoll_Ort: 'Ort', label_Protokoll_Datum: 'Datum',
    label_Messwerte_RE: 'Erdungswiderstand (Re):',
    dt_01_dc_01_name: 'Nr.', dt_01_dc_02_name: 'Stromkreis', dt_01_dc_03_name: 'Leitungsart',
    dt_01_dc_04_name: 'Leiteranzahl', dt_01_dc_05_name: 'Leiterquerschnitt', dt_01_dc_06_name: 'Charakteristik',
    dt_01_dc_07_name: 'Nennstrom', dt_01_dc_08_name: 'ZS_IK', dt_01_dc_09_name: 'ZI_IK', dt_01_dc_10_name: 'RISO',
    dt_01_dc_11_name: 'RCD_IN', dt_01_dc_12_name: 'RCD_IDN', dt_01_dc_13_name: 'IF_ID', dt_01_dc_14_name: 'IDN_TA',
    dt_01_dc_15_name: 'IF_UB', dt_01_dc_16_name: 'RLO', dt_01_dc_17_name: 'Bestanden',
    dt_01_dc_18_name: 'Nr.', dt_01_dc_19_name: 'Objekt', dt_01_dc_20_name: 'Dokumentationstext',
    dt_01_dc_21_name: 'Art', dt_01_dc_22_name: 'Bewertung',
    unterschrift_kunde_file: '', unterschrift_file: '', checkBox_Protokoll_Kein_Datum: '', 'Param_Anzahl_Ausführungen': '',
  };
  Checklist.items.protokollierung.forEach((it, i) => { P['label_Protokoll_' + (i + 1)] = it; });
  if (variant === 'stromkreis') {
    for (const k of ['label_Stammdaten_ProtokollNR', 'label_Stammdaten_KundenNR', 'label_Stammdaten_AuftragsNR',
      'label_Stammdaten_Kunde_Name', 'label_Stammdaten_Auftragnehmer_Name', 'label_Stammdaten_Kunde_Beauftragter',
      'label_Stammdaten_Auftragnehmer_Prüfer', 'label_Anlage_Anlage', 'label_Anlage_Zählernummer',
      'label_Anlage_Zählerstand', 'label_Anlage_Netzform', 'groupBox_Prüfung_Grund']) P[k] = (P[k] || '') + ':';
    P.label_Anlage_Netz = 'Netz:'; P.label_Anlage_EVU = 'VNB/EVU:'; P['groupBox_Prüfung_Messgeräte'] = 'Verwendete Messgeräte:';
  }
  P.textBox_Stammdaten_ProtokollNR = s('protokollnr');
  P.textBox_Stammdaten_KundenNR = p['etc.id'] ? p['etc.id'] : 'C' + Core.pad(parseInt(s('ident'), 10) || 0, 7);
  P.textBox_Stammdaten_AuftragsNR = s('auftrag');
  P.textBox_Stammdaten_Kunde_Name = c.name;
  P.textBox_Stammdaten_Kunde_Anschrift = s('adresse');
  P.textBox_Stammdaten_Kunde_Ort = [s('plz'), s('ort')].filter((x) => x).join(' ');
  P.textBox_Stammdaten_Kunde_Ansprechpartner = s('ansprechpartner');
  P.textBox_Stammdaten_Auftragnehmer_Name = S('an.firma') || '';
  P.textBox_Stammdaten_Auftragnehmer_Anschrift = S('an.anschrift') || '';
  P.textBox_Stammdaten_Auftragnehmer_Ort = S('an.plzort') || '';
  P['textBox_Stammdaten_Auftragnehmer_Prüfer'] = s('pruefer');
  P.textBox_Anlage_Anlage = s('anlage');
  P['textBox_Anlage_Zählernummer'] = s('zaehlernr');
  P['textBox_Anlage_Zählerstand'] = s('zaehlerstand');
  P.textBox_Anlage_Netz_V = s('spannung');
  P.textBox_Anlage_Netz_Hz = s('frequenz') || '50';
  P.textBox_Anlage_EVU = s('evu');
  ['TN-C', 'TN-S', 'TN-C-S', 'TT', 'IT'].forEach((f, i) => { P['checkBox_Anlage_NetzForm_' + (i + 1)] = s('netz') === f ? 'X' : ''; });
  P['dateTimePicker_Prüfung_Beginn'] = s('beginn') || s('datum');
  P['dateTimePicker_Prüfung_Ende'] = s('ende') || s('datum');
  P['label_Prüfung_Grund'] = s('pruefgrund');
  P['label_Prüfung_Durchgeführt_Nach'] = s('norm');
  P['label_Prüfung_Messgerät'] = s('messgeraet');
  Checklist.items.protokollierung.forEach((item, i) => {
    const v = p[Checklist.key('protokollierung', item)] || '';
    P['radioButton_Protokoll_OK_' + (i + 1)] = v === 'ja' ? 'X' : '';
    P['radioButton_Protokoll_nOK_' + (i + 1)] = v === 'nein' ? 'X' : '';
  });
  P['dateTimePicker_Protokoll_Nächste_Prüfung'] = s('naechste');
  P.textBox_Protokoll_Zyklus = s('zyklus');
  P.checkBox_Protokoll_Termin_Instandsetzung = s('instandsetzung') ? 'X' : '';
  P.dateTimePicker_Protokoll_Termin_Instandsetzung = s('instandsetzung');
  P.textBox_Protokoll_Bemerkung = s('bemerkung');
  P.textBox_Protokoll_Ort = s('protokollort');
  P.dateTimePicker_Protokoll_Datum = s('ende') || s('datum');
  const all = allNodes(c);
  const res = all.flatMap((n) => DeviceData.measurements(n)).filter((m) => m.type === 'RE')
    .flatMap((m) => m.results.filter((r) => r.variable === 'RE' && r.value != null));
  const re = res.length ? res.reduce((a, b) => (b.value > a.value ? b : a)) : null;
  let reS = re ? ' ' + etcValue(re.raw, re.unit) : null;
  if (reS == null) { const n = all.find((x) => x.props.re); if (n) reS = ` ${n.props.re} Ohm`; }
  if (reS == null) { const n = all.find((x) => x.props['vp.erdung']); if (n) reS = ` ${n.props['vp.erdung']} mOhm`; }
  P.Param_ms_RE_mw_re = reS || '';
  P.bemerkungstexte_hidden = Remarks.list(c).length ? 'False' : 'True';
  P.dokumentationstexte_hidden = all.some((n) => DeviceData.reports(n).length) ? 'False' : 'True';
  return P;
}

function color(name) {
  switch ((name || '').toLowerCase()) {
    case 'gainsboro': return [220 / 255, 220 / 255, 220 / 255];
    case 'whitesmoke': return [245 / 255, 245 / 255, 245 / 255];
    case 'silver': return [192 / 255, 192 / 255, 192 / 255];
    case 'white': return [1, 1, 1];
    case 'red': return [1, 0, 0];
    case 'green': return [0, 128 / 255, 0];
    default: return [0, 0, 0];
  }
}

function fontOf(kit, it) { return kit.arial(it.family, it.size, it.bold); }
const wraps = (s) => /[ \-\/]/.test(s);

function neededHeight(kit, s, it) {
  if (!s) return it.h;
  const width = (it.vertical ? it.h : it.w) * cm - (it.pad[0] + it.pad[2]);
  const h = kit.height(s, fontOf(kit, it), Math.max(width, 1), wraps(s));
  return (Math.ceil(h) + it.pad[1] + it.pad[3]) / cm;
}

function drawBorder(kit, r, w, c) {
  const sides = [[r.x, r.y, r.x + r.w, r.y], [r.x, r.y, r.x, r.y + r.h], [r.x, r.y + r.h, r.x + r.w, r.y + r.h], [r.x + r.w, r.y, r.x + r.w, r.y + r.h]];
  for (let i = 0; i < 4; i++) if (w[i] > 0) kit.line(...sides[i], color(c[i]), w[i]);
}

function drawText(kit, s, it, x, y, w, h, colorName) {
  const r = { x: x * cm, y: y * cm, w: w * cm, h: h * cm };
  if (it.bg) kit.fillRect(r.x, r.y, r.w, r.h, color(it.bg));
  drawBorder(kit, r, it.border, it.borderColor);
  if (!s) return;
  const f = fontOf(kit, it), col = color(colorName || it.color), wrap = wraps(s);
  const align = it.align === 'Center' ? 'center' : it.align === 'Right' ? 'right' : 'left';
  if (it.vertical) {
    const innerW = r.h - it.pad[1] - it.pad[3];
    const th = kit.height(s, f, innerW, wrap);
    const xOff = r.w - it.pad[0] - Math.ceil(th);
    const d = kit.doc;
    d.save(); d.translate(r.x + r.w, r.y); d.rotate(90, { origin: [0, 0] });
    kit.text(s, f, it.pad[1], Math.max(it.pad[2], xOff), { w: innerW, align, color: col, wrap });
    d.restore();
  } else {
    const ax = r.x + it.pad[0], ay = r.y + it.pad[1], aw = r.w - it.pad[0] - it.pad[2], ah = r.h - it.pad[1] - it.pad[3];
    const th = kit.height(s, f, aw, wrap);
    let y0 = ay;
    if (it.valign === 'Middle') y0 = ay + Math.max(0, (ah - th) / 2);
    if (it.valign === 'Bottom') y0 = ay + ah - th;
    const maxH = Math.max(ah, Math.min(th, ah + 2));
    kit.text(s, f, ax, y0, { w: aw, align, color: col, wrap, maxH });
  }
}

function evalExpr(expr, P, page = 0, total = 0) {
  if (expr.includes('Globals.PageNumber')) return `${page} / ${total}`;
  if (!expr.includes('Parameters!')) return expr;
  return expr.replace(/=?Parameters!([\wäöüÄÖÜß]+)\.Value/g, (_, n) => (P[n] != null ? P[n] : ''));
}
function isHidden(expr, P) {
  if (!expr || expr.includes('RowNumber') || expr.includes('Fields!')) return false;
  let m = /Parameters!([\wäöüÄÖÜß]+)\.Value\s*=\s*"([^"]*)"\s*,\s*(True|False)/.exec(expr);
  if (m) { const t = m[3] === 'True'; return (P[m[1]] || '') === m[2] ? t : !t; }
  m = /^=Parameters!([\wäöüÄÖÜß]+)\.Value$/.exec(expr);
  if (m) return (P[m[1]] || '').toLowerCase() === 'true';
  return false;
}

/// Seiten aufbauen; deps: { kit, image(path)→{data,width,height}|null, imageFile(name)→path|null, logo()→path|null }
function render(customer, variant, deps) {
  L = ETC.requireLayout();
  const kit = deps.kit;
  const P = parameters(customer, variant);
  const pages = [[]];
  const add = (pg, op) => { while (pages.length <= pg) pages.push([]); pages[pg].push(op); };
  const items = VARIANTS[variant].items.map(LI);
  const item = (name) => items.find((x) => x.name === name) || null;

  const checkRows = (list) => Checklist.items[list].map((it) => [it, customer.props[Checklist.key(list, it)] || '']);
  const besRows = checkRows('besichtigung'), erpRows = checkRows('erprobung');
  const besRowH = L.Tablix2_rows[0], erpRowH = L.Tablix5_rows[0];
  const heights = (rows, base, w) => { const it = LI({ size: 9, w }); return rows.map((r) => Math.max(base, neededHeight(kit, r[0], it) + 0.06)); };
  const besHalf = Math.floor((besRows.length + 1) / 2), erpHalf = Math.floor((erpRows.length + 1) / 2);
  const besL = heights(besRows.slice(0, besHalf), besRowH, 6.66615), besR = heights(besRows.slice(besHalf), besRowH, 6.69531);
  const erpL = heights(erpRows.slice(0, erpHalf), erpRowH, 6.68318), erpR = heights(erpRows.slice(erpHalf), erpRowH, 6.69531);
  const sum = (a) => a.reduce((x, y) => x + y, 0);
  const besGrow = Math.max(0, Math.max(sum(besL), sum(besR)) - besRowH);
  const erpGrow = Math.max(0, Math.max(sum(erpL), sum(erpR)) - erpRowH);
  const tableHeights = { Tablix2: besL, Tablix3: besR, Tablix4: erpL, Tablix5: erpR };

  const r7 = item('rectangle7'), r6 = item('rectangle6'), r8 = item('rectangle8');
  if (!r7 || !r6 || !r8) return pages;
  const r7Bottom = r7.y + r7.h, r6Bottom = r6.y + r6.h;
  const shift = (y) => (y >= r7Bottom - 0.001 ? besGrow : 0) + (y >= r6Bottom - 0.001 ? erpGrow : 0);
  const page1Bottom = r8.y + r8.h;
  const overflow = (page1Bottom + shift(page1Bottom)) > contentBottom;
  const groupPage = {};
  if (overflow && item('rectangle3')) {
    const r3 = item('rectangle3');
    const dy = topStart - (r3.y + shift(r3.y));
    for (const g of ['rectangle3', 'rectangle8', 'Rectangle10']) groupPage[g] = { page: 1, dy };
  }
  const restStart = page1Bottom;
  let cursorPage = overflow ? 1 : 0;
  const r5 = item('Rectangle5');
  const page2Base = topStart - r5.y;

  const rows = measurementRows(customer, variant);
  const cols = VARIANTS[variant].columns;
  const headerItem = LI({ size: 8, bold: true, bg: 'WhiteSmoke', border: [0.25, 0.25, 0.25, 0.25], pad: [2, 2, 2, 2], vertical: true });
  const cellItem = LI({ size: 6, border: [0.25, 0.25, 0.25, 0.25], pad: [2, 2, 2, 2] });
  const headers = []; for (let i = 1; i <= 17; i++) headers.push(P['dt_01_dc_' + String(i).padStart(2, '0') + '_name'] || '');
  const hf = fontOf(kit, headerItem);
  const headerH = Math.max(L.table1_rows[0], Math.max(...headers.map((h) => (Math.ceil(kit.width(h, hf)) + 6) / cm)));

  cursorPage += 1;
  const flowY = page2Base;
  const tableTop = r5.y + 0.53528 + flowY;
  let curPage = cursorPage, y = tableTop;
  const t50 = item('textbox50');
  if (t50) { const pg = curPage; add(pg, () => drawText(kit, evalExpr(t50.value, P), t50, t50.x, t50.y + flowY, t50.w, t50.h)); }
  const drawHeader = (page, top) => {
    let x = r5.x;
    cols.forEach((w, i) => { const xx = x; add(page, () => drawText(kit, headers[i], headerItem, xx, top, w, headerH)); x += w; });
  };
  drawHeader(curPage, y); y += headerH;
  for (const row of rows) {
    const rh = Math.max(L.table1_rows[1], Math.max(...row.cells.map((s, i) => neededHeight(kit, s, LI(Object.assign({}, cellItem, { w: cols[i], bold: row.bold }))))));
    if (y + rh > contentBottom) { curPage += 1; y = topStart; drawHeader(curPage, y); y += headerH; }
    let x = r5.x;
    cols.forEach((w, i) => {
      const it = LI(Object.assign({}, cellItem, { bold: row.bold }));
      const s = row.cells[i], xx = x, yy = y, pg = curPage;
      const cn = i === 16 ? (row.passed === 'Nein' ? 'Red' : 'Green') : null;
      add(pg, () => drawText(kit, s, it, xx, yy, w, rh, cn));
      x += w;
    });
    y += rh;
  }

  let after = y + (item('textbox249').y - (r5.y + r5.h));
  if (after + 0.4 > contentBottom) { curPage += 1; after = topStart; }
  for (const n of ['textbox249', 'textbox254']) {
    const t = item(n); if (!t) continue;
    const pg = curPage, yy = after;
    add(pg, () => drawText(kit, evalExpr(t.value, P), t, t.x, yy, t.w, t.h));
  }
  after += 0.4;

  if (P.dokumentationstexte_hidden !== 'True' && item('Rectangle14') && item('textbox49')) {
    const r14 = item('Rectangle14'), t49 = item('textbox49');
    let top = after + (r14.y - (item('textbox249').y + 0.4));
    if (top + 1.2 > contentBottom) { curPage += 1; top = topStart; }
    const pg0 = curPage, titleY = top + (t49.y - r14.y);
    add(pg0, () => drawText(kit, evalExpr(t49.value, P), t49, t49.x, titleY, t49.w, t49.h));
    const dcols = L.table2, dx0 = r14.x + 0.49742;
    let dy = top + 0.64111;
    const dhead = [18, 19, 20, 21, 22].map((i) => P['dt_01_dc_' + i + '_name'] || '');
    const dh = LI(Object.assign({}, headerItem, { vertical: false, valign: 'Bottom' }));
    const dHeader = (page, t) => { let x = dx0; dcols.forEach((w, i) => { const xx = x; add(page, () => drawText(kit, dhead[i], dh, xx, t, w, L.table2_rows[0])); x += w; }); };
    let pg = curPage;
    dHeader(pg, dy); dy += L.table2_rows[0];
    let nr = 0;
    for (const n of allNodes(customer)) for (const r of DeviceData.reports(n)) {
      nr += 1;
      const bew = r.passed === true ? 'bestanden' : r.passed === false ? 'nicht bestanden' : '';
      const cells = [String(nr), n.name, r.text, r.type, bew];
      const rh = Math.max(L.table2_rows[1], Math.max(...cells.map((s, i) => neededHeight(kit, s, LI(Object.assign({}, cellItem, { w: dcols[i] }))))));
      if (dy + rh > contentBottom) { pg += 1; dy = topStart; dHeader(pg, dy); dy += L.table2_rows[0]; }
      let x = dx0;
      dcols.forEach((w, i) => { const s = cells[i], xx = x, yy = dy, p2 = pg; add(p2, () => drawText(kit, s, cellItem, xx, yy, w, rh)); x += w; });
      dy += rh;
    }
    curPage = pg; after = dy;
  }

  const remarks = Remarks.list(customer);
  const t65 = item('textbox65');
  if (P.bemerkungstexte_hidden !== 'True' && t65) {
    let top = after + 0.5, pg = curPage;
    const firstH = remarks.length ? 1.3 + (deps.imageFile(remarks[0].image) ? 9.33 : 0) : 0.7;
    if (top + 0.5 + firstH > contentBottom) { pg += 1; top = topStart; }
    const ty = top, p0 = pg;
    add(p0, () => drawText(kit, evalExpr(t65.value, P), t65, t65.x, ty, t65.w, t65.h));
    let yy = top + t65.h;
    const head = LI({ size: 10, bold: true, pad: [2, 2, 2, 2], w: 19.7 });
    const body = LI({ size: 9, pad: [2, 2, 2, 2], w: 19.7 });
    for (const r of remarks) {
      const fp = deps.imageFile(r.image);
      const img = fp ? deps.image(fp) : null;
      const hT = Math.max(0.63, neededHeight(kit, r.title, head)), hB = r.text ? Math.max(0.63, neededHeight(kit, r.text, body)) : 0;
      const hI = img ? 9.17854 + 0.15 : 0;
      if (yy + hT + hB + hI > contentBottom) { pg += 1; yy = topStart; }
      const y1 = yy, x0 = t65.x, p1 = pg;
      add(p1, () => {
        drawText(kit, r.title, head, x0, y1, 19.7, hT);
        if (hB > 0) drawText(kit, r.text, body, x0, y1 + hT, 19.7, hB);
        if (img) {
          const bw = 19.7 * cm, bh = 9.17854 * cm, sc = Math.min(bw / img.width, bh / img.height);
          kit.image(img, x0 * cm, (y1 + hT + hB + 0.15) * cm, img.width * sc, img.height * sc);
        }
      });
      yy += hT + hB + hI + 0.3;
    }
    curPage = pg;
  }

  const flowGroups = new Set(['Rectangle5', 'Rectangle14', 'rectangle9', 'textbox249', 'textbox254', 'FOOTER']);
  for (const it of items) {
    if (flowGroups.has(it.group) || !(it.y < restStart + 0.001)) continue;
    if (isHidden(it.hidden, P)) continue;
    const gp = groupPage[it.group];
    const page = gp ? gp.page : 0;
    const yy = it.y + shift(it.y) + (gp ? gp.dy : 0);
    let hh = it.h;
    if (it.name === 'rectangle7') hh += besGrow;
    if (it.name === 'rectangle6') hh += erpGrow;
    const t = it;
    switch (it.kind) {
      case 'text': { const s = evalExpr(it.value, P); add(page, () => drawText(kit, s, t, t.x, yy, t.w, hh)); break; }
      case 'rect': add(page, () => {
        const r = { x: t.x * cm, y: yy * cm, w: t.w * cm, h: hh * cm };
        if (t.bg) kit.fillRect(r.x, r.y, r.w, r.h, color(t.bg));
        drawBorder(kit, r, t.border, t.borderColor);
      }); break;
      case 'line': add(page, () => kit.line(t.x * cm, yy * cm, (t.x + t.w) * cm, yy * cm, color(t.borderColor[0]), Math.max(t.border[0], 0.5))); break;
      case 'image': {
        if (t.name !== 'image1') break;
        const lp = deps.logo(); const img = lp ? deps.image(lp) : null;
        if (img) add(page, () => {
          const bw = t.w * cm, bh = hh * cm, sc = Math.min(bw / img.width, bh / img.height);
          kit.image(img, t.x * cm, yy * cm, img.width * sc, img.height * sc);
        });
        break;
      }
      case 'table': {
        const half = besHalf, halfE = erpHalf;
        let rd, textX, textW, boxB;
        switch (t.name) {
          case 'Tablix2': rd = besRows.slice(0, half); boxB = 1.7; textX = 2.80604; textW = 6.66615; break;
          case 'Tablix3': rd = besRows.slice(half); boxB = 1.8; textX = 2.90469; textW = 6.69531; break;
          case 'Tablix4': rd = erpRows.slice(0, halfE); boxB = 1.68297; textX = 2.78901; textW = 6.68318; break;
          default: rd = erpRows.slice(halfE); boxB = 1.78297; textX = 2.88766; textW = 6.69531;
        }
        const box = LI({ size: 7, family: 'Arial Black', align: 'Center', valign: 'Middle', border: [0.75, 0.75, 0.75, 0.75], pad: [0, 0, 0, 1], w: 0.3, h: 0.33528 });
        const txt = LI({ size: 9, w: textW, h: 0.4 });
        const hs = tableHeights[t.name] || [];
        rd.forEach((r, i) => {
          const ry = yy + sum(hs.slice(0, i));
          const ok = r[1] === 'i.O.' ? 'X' : '', nok = r[1] === 'n.i.O.' ? 'X' : '';
          const th = (i < hs.length ? hs[i] : 0.45) - 0.05;
          add(page, () => {
            drawText(kit, ok, box, t.x + 0.5, ry + 0.1, 0.3, 0.33528);
            drawText(kit, nok, box, t.x + boxB, ry + 0.1, 0.3, 0.33528);
            drawText(kit, r[0], txt, t.x + textX, ry + 0.05, textW, th);
          });
        });
        break;
      }
      default: break;
    }
  }
  return pages;
}

/// Seiten in das PDF schreiben (ab Seite `from`)
function drawPages(customer, variant, pages, deps, from = 0) {
  const kit = deps.kit, doc = kit.doc;
  const P = parameters(customer, variant);
  const footer = VARIANTS[variant].items.map(LI).filter((x) => x.group === 'FOOTER');
  const total = pages.length;
  pages.forEach((ops, i) => {
    if (i < from) return;
    doc.addPage({ size: [pageW * cm, pageH * cm], margin: 0 });
    for (const op of ops) op();
    const fy = pageH - footerH;
    for (const f of footer) {
      if (f.kind === 'line') kit.line(f.x * cm, (fy + f.y) * cm, (f.x + f.w) * cm, (fy + f.y) * cm, color(f.borderColor[0]), Math.max(f.border[0], 0.5));
      else if (f.kind === 'text') drawText(kit, evalExpr(f.value, P, i + 1, total), f, f.x, fy + f.y, f.w, f.h);
    }
  });
}

const available = () => !!ETC.layout();
module.exports = { available, render, drawPages, parameters, variantOf, cm, pageW, pageH };
