// Fundorte einer installierten ETC-Software (Electric Testing Center) und Laden des Berichtslayouts.
// Das Layout der Messwerttabelle wird zur Laufzeit aus der ETC-Berichtsvorlage (.rdlc) gelesen und
// nur lokal zwischengespeichert. Es ist bewusst nicht Teil dieses Projekts.
const fs = require('fs');
const path = require('path');
const os = require('os');
const { S } = require('../shared/core');

const LAYOUT_VERSION = 1;
const ETC_NAME = path.join('Gossen-Metrawatt', 'Electric Testing Center');

/// Mögliche Installationsordner „Electric Testing Center“, eigene Einstellung zuerst
function roots() {
  const c = [];
  const own = S('etc.programm'); if (own) c.push(own);
  const tr = S('dev.etcTransfer'); if (tr) c.push(path.resolve(tr, '..', '..'));
  for (const env of ['ProgramFiles(x86)', 'ProgramFiles', 'ProgramW6432', 'ProgramData']) if (process.env[env]) c.push(path.join(process.env[env], ETC_NAME));
  c.push(path.join(os.homedir(), 'Desktop', 'ETC', 'ETC Windows ', ETC_NAME));
  return [...new Set(c)].filter((d) => { try { return fs.statSync(d).isDirectory(); } catch (e) { return false; } });
}

function find(...rel) {
  for (const r of roots()) { const f = path.join(r, ...rel); if (fs.existsSync(f)) return f; }
  return null;
}

const logo = () => find('Protocol', 'Picture', 'de', 'GM.bmp');

let cacheFile = null, memo = null;
function setCacheDir(dir) { cacheFile = path.join(dir, 'etc-layout.json'); memo = null; }

/// Layout aus den Vorlagen lesen; null, wenn ETC nicht gefunden wurde
function readTemplates() {
  const stkr = find('Protocol', 'Reports', 'de', 'report_Profitest_SII_STKR_de.rdlc');
  const bm = find('Protocol', 'Reports', 'de', 'report_Profitest_SII_BM_de.rdlc');
  if (!stkr || !bm) return null;
  const { parse } = require('./pdf/rdlc');
  const s = parse(fs.readFileSync(stkr, 'utf8')), b = parse(fs.readFileSync(bm, 'utf8'));
  const need = ['table1', 'table1_rows', 'table2', 'table2_rows', 'Tablix2_rows', 'Tablix5_rows'];
  if (need.some((k) => !s.tables[k]) || !b.tables.table1) throw new Error('Die ETC-Berichtsvorlage hat ein unbekanntes Format: ' + stkr);
  return Object.assign({ version: LAYOUT_VERSION, quelle: path.dirname(stkr), stkr: s.items, bm: b.items }, s.tables, { table1_bm: b.tables.table1 });
}

/// Layout holen: Zwischenspeicher, sonst aus der ETC-Installation. Ohne beides null.
function layout(opts = {}) {
  if (memo && !opts.reload) return memo;
  if (!opts.reload && cacheFile && fs.existsSync(cacheFile)) {
    try { const c = JSON.parse(fs.readFileSync(cacheFile, 'utf8')); if (c.version === LAYOUT_VERSION) return (memo = c); } catch (e) { /* neu lesen */ }
  }
  const l = readTemplates();
  if (!l) return null;
  if (cacheFile) { try { fs.writeFileSync(cacheFile, JSON.stringify(l)); } catch (e) { /* nur Zwischenspeicher */ } }
  return (memo = l);
}

class MissingLayout extends Error {
  constructor() {
    super('Für die ETC-Messwerttabelle wird die Berichtsvorlage einer installierten ETC-Software gebraucht. '
      + 'Sie wurde nicht gefunden. Bitte ETC installieren oder unter Einstellungen › ETC-Software den Ordner „Electric Testing Center“ angeben.');
    this.code = 'ETC_LAYOUT';
  }
}
function requireLayout() { const l = layout(); if (!l) throw new MissingLayout(); return l; }

module.exports = { roots, find, logo, layout, requireLayout, setCacheDir, MissingLayout };
