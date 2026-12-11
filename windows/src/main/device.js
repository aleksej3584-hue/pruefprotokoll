// Verbindung zum PROFITEST M über die virtuelle serielle USB-Schnittstelle (COM-Port)
// Port von DeviceLink.swift, DeviceSync.swift und SelectionLists.swift.
//
// - jede Zeile endet mit "\n", Zeichensatz Windows-1252, 9600 Baud 8N1 ohne Handshake (wie ETC)
// - Antworten: "<Fehlercode>;<Wert>", 0 = OK
// - XML-Abfragen: erste Zeile Status, dann XML bis zur Zeile "</PROFITEST_M>"
// - Datenbank senden: "XML:SET:DATABASE\r\n", dann Datei zeilenweise (getrimmt), dann noch einmal "</PROFITEST_M>",
//   danach bis 20 s auf die Quittung "0" warten
const fs = require('fs');
const path = require('path');
const os = require('os');
const iconv = require('iconv-lite');
const X = require('./xml');
const ETCF = require('./etcformat');
const Core = require('../shared/core');
const { Catalog, S } = Core;

const XML_END = '</PROFITEST_M>';
/// Befehle, die nie gesendet werden dürfen (Gerät könnte unbrauchbar werden oder Daten verlieren)
const FORBIDDEN = ['SYS:RESET', 'SYS:INIT', 'DATABASE:DELETE', 'IDN:SET', 'UPD:', 'FLASHER:', 'CONFIG:LOAD',
  'SYS:FACTORY', 'FSXML:VOLUME:FORMAT', 'FSXML:FILE:REMOVE', 'FSXML:DIR:REMOVE'];

const ERR = {
  200: 'Befehl unbekannt', 201: 'falsche Parameteranzahl', 202: 'Parameter außerhalb des Bereichs', 203: 'nicht vorhanden',
  300: 'Daten nicht verfügbar', 401: 'Daten nicht verfügbar', 301: 'Messung nicht gestartet', 302: 'Messung läuft nicht mehr',
  303: 'Messung läuft noch', 305: 'Werte außerhalb des Bereichs', 306: 'Fehler Differenzstrom', 307: 'Spannung an der Sonde',
  308: 'Kurzschlussstrom zu hoch', 309: 'Messteil braucht Versorgung', 310: 'Kontaktfläche nicht berührt',
  311: 'Kurzschlussstrom nicht erfolgreich', 312: 'Spannung am PE', 313: 'Sondenerkennung fehlgeschlagen', 314: 'Sicherung defekt',
  304: 'Zugriff verweigert', 400: 'interne Funktion antwortet nicht', 402: 'Funktion konnte nicht ausgeführt werden',
  403: 'nicht erlaubt', 404: 'nicht initialisiert', 500: 'allgemeiner Gerätefehler', 501: 'allgemeiner Gerätefehler',
  502: 'allgemeiner Gerätefehler', 504: 'allgemeiner Gerätefehler',
};
const errorText = (c) => ERR[c] || 'unbekannt';
class LinkError extends Error {}
const errOpen = (s) => new LinkError('Schnittstelle konnte nicht geöffnet werden: ' + s);
const errTimeout = (c) => new LinkError(`Keine Antwort vom Prüfgerät (${c}). Ist das Gerät eingeschaltet und im Hauptmenü?`);
const errDevice = (code, c) => new LinkError(`Prüfgerät meldet Fehler ${code} (${errorText(code)}) bei ${c}`);
const errIO = (s) => new LinkError('Übertragungsfehler: ' + s);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// ---------------------------------------------------------------- Schnittstellen
function SerialPortClass() { return require('serialport').SerialPort; }

async function ports() {
  let list = [];
  try { list = await SerialPortClass().list(); } catch (e) { return []; }
  const out = list.map((p) => {
    const vendor = parseInt(p.vendorId || '0', 16) || 0, product = parseInt(p.productId || '0', 16) || 0;
    return { path: p.path, name: p.friendlyName || p.manufacturer || p.path, vendor, product, isGossen: vendor === 0x1CD7 || vendor === 0x1C7D };
  }).filter((p) => p.vendor || /^COM\d+/i.test(p.path) || /usbmodem|usbserial|ttyACM|ttyUSB/.test(p.path));
  out.sort((a, b) => (a.isGossen ? 0 : 1) - (b.isGossen ? 0 : 1) || a.path.localeCompare(b.path, undefined, { numeric: true }));
  return out;
}
function deviceName(p) {
  const k = p.vendor.toString(16) + ':' + p.product.toString(16);
  return ({ '1cd7:108': 'PROFITEST M (MBASE/MTECH/MPRO/MXTRA)', '1cd7:100': 'PROFITEST M (MBASE/MTECH/MPRO/MXTRA)',
    '1c7d:100': 'PROFITEST M (MBASE/MTECH/MPRO/MXTRA)', '1cd7:116': 'PROFITEST INTRO', '1cd7:117': 'PROFITEST PRIME',
    '1cd7:112': 'SECUTEST SI+', '1cd7:504': 'SECUSTORE' })[k] || p.name;
}

// ---------------------------------------------------------------- DeviceLink
class DeviceLink {
  constructor(portPath, log) { this.path = portPath; this.log = log || (() => {}); this.buf = Buffer.alloc(0); this.port = null; this.waiter = null; }

  async open() {
    const SP = SerialPortClass();
    this.port = new SP({ path: this.path, baudRate: 9600, dataBits: 8, parity: 'none', stopBits: 1, rtscts: false,
      xon: false, xoff: false, xany: false, hupcl: false, autoOpen: false });
    await new Promise((res, rej) => this.port.open((e) => (e ? rej(errOpen(e.message)) : res())));
    this.port.on('data', (d) => { this.buf = Buffer.concat([this.buf, d]); if (this.waiter) { const w = this.waiter; this.waiter = null; w(); } });
    this.port.on('error', () => {});
    await new Promise((res) => this.port.flush(() => res()));
    this.buf = Buffer.alloc(0);
  }
  async close() {
    if (!this.port) return;
    const p = this.port; this.port = null;
    if (p.isOpen) await new Promise((res) => p.close(() => res()));
  }
  _wait(ms) {
    return new Promise((res) => {
      const t = setTimeout(() => { this.waiter = null; res(); }, ms);
      this.waiter = () => { clearTimeout(t); res(); };
    });
  }
  async writeRaw(s) {
    const data = iconv.encode(s, 'win1252');
    await new Promise((res, rej) => {
      const t = setTimeout(() => rej(errTimeout('Schreiben')), 15000);
      this.port.write(data, (e) => { if (e) { clearTimeout(t); rej(errIO(e.message)); } });
      this.port.drain((e) => { clearTimeout(t); e ? rej(errIO(e.message)) : res(); });
    });
  }
  async sendLine(s) {
    const up = s.toUpperCase();
    if (FORBIDDEN.some((f) => up.startsWith(f))) throw errIO(`Befehl ${s} ist gesperrt`);
    this.log('→ ' + s);
    await this.writeRaw(s + '\n');
  }
  async readLine(timeout = 15000, context = '') {
    const deadline = Date.now() + timeout;
    for (;;) {
      const i = this.buf.indexOf(0x0A);
      if (i >= 0) {
        let line = this.buf.slice(0, i);
        this.buf = this.buf.slice(i + 1);
        if (line[line.length - 1] === 0x0D) line = line.slice(0, -1);
        return iconv.decode(line, 'win1252');
      }
      const left = deadline - Date.now();
      if (left <= 0) throw errTimeout(context);
      await this._wait(Math.min(left, 200));
    }
  }
  async readBytes(count, timeout = 15000) {
    const deadline = Date.now() + timeout;
    while (this.buf.length < count) {
      const left = deadline - Date.now();
      if (left <= 0) throw errTimeout('Daten');
      await this._wait(Math.min(left, 200));
    }
    const out = this.buf.slice(0, count); this.buf = this.buf.slice(count);
    return out;
  }
  /// Einzelbefehl mit Antwort "0;Wert"
  async query(cmd, timeout = 5000) {
    await this.sendLine(cmd);
    const answer = await this.readLine(timeout, cmd);
    this.log('← ' + answer);
    const i = answer.indexOf(';');
    const code = (i >= 0 ? answer.slice(0, i) : answer).trim();
    if (code !== '0') throw errDevice(code, cmd);
    return i >= 0 ? answer.slice(i + 1) : '';
  }
  async tryQuery(cmd, timeout) { try { return await this.query(cmd, timeout); } catch (e) { return ''; } }

  /// XML-Abfrage: Statuszeile, dann Zeilen bis "</PROFITEST_M>"
  async receiveXML(cmd, progress) {
    await this.sendLine(cmd);
    const lines = [];
    const first = await this.readLine(15000, cmd);
    this.log('← ' + first.slice(0, 40));
    if (first.startsWith('<')) lines.push(first);
    else {
      const code = first.split(';')[0].trim(), n = parseInt(code, 10);
      if (!isNaN(n) && n !== 0) throw errDevice(code, cmd);
    }
    while (!lines.length || lines[lines.length - 1].trim().toUpperCase() !== XML_END) {
      lines.push(await this.readLine(15000, cmd));
      if (lines.length % 50 === 0 && progress) progress(lines.length);
    }
    this.log(`← ${lines.length} Zeilen XML`);
    return lines.join('\r\n') + '\r\n';
  }

  /// Wie ETC: vor der Kennungsabfrage „</PROFITEST_M>“ senden und die Antwort verwerfen
  async wake() {
    for (let attempt = 1; attempt <= 2; attempt++) {
      this.log(`→ </PROFITEST_M> (wecken${attempt > 1 ? ', Versuch ' + attempt : ''})`);
      try { await this.writeRaw(XML_END + '\n'); } catch (e) { /* weiter */ }
      try { const a = await this.readLine(1500, 'wecken'); this.log('← ' + a); break; } catch (e) { /* weiter */ }
      await sleep(500);
    }
    await sleep(200);
    this.buf = Buffer.alloc(0);
  }

  /// Kennung lesen: feste Folge von Abfragen, Fehler einzelner Abfragen werden übergangen
  async readIdent() {
    await this.wake();
    const i = {};
    await this.tryQuery('IDN:GET:INTERNORDERNO');
    i.manufacturer = await this.tryQuery('IDN:GET:MANUFACTURER');
    i.orderno = await this.tryQuery('IDN:GET:ORDERNO');
    i.type = await this.tryQuery('IDN:GET:TYPE');
    i.serialno = await this.tryQuery('IDN:GET:SERIALNO');
    i.firmware = await this.tryQuery('IDN:GET:FIRMWARE');
    i.hardware = await this.tryQuery('IDN:GET:HARDWARE');
    i.calibdate = await this.tryQuery('IDN:GET:CALIBDATE');
    i.protocolVersion = await this.tryQuery('IDN:GET:PROTOCOL');
    await this.tryQuery('IDN:GET:INTERNORDERNO');
    await this.tryQuery('IDN:GET:INTERNTYPE');
    i.recalibdate = await this.tryQuery('IDN:GET:RECALIBDATE');
    i.adjustmentdate = await this.tryQuery('IDN:GET:ADJUSTMENTDATE');
    await this.tryQuery('IDN:GET:XML');
    if (!i.type && !i.serialno) throw errTimeout('IDN:GET');
    i.summary = `${i.type} · Serien-Nr. ${i.serialno} · FW ${i.firmware}`;
    return i;
  }
  async readClock() { return `${await this.tryQuery('SYS:GET:DATE')} ${await this.tryQuery('SYS:GET:TIME')}`; }
  async setTextMode(showIdent = false) { await this.query('SYS:SET:TEXTMODE ' + (showIdent ? 0 : 1)); }
  async readCulture() { return this.tryQuery('SYS:GET:CULTURE'); }
  async announceDatabaseTransfer() { await this.query('XML:SET:DATABASE', 15000); }
  async setSelectionIndex(list, index) { await this.query(`SLL:SET:SELECTEDINDEX ${list} ${index}`); }
  async setClock(date = new Date()) {
    const p = (n) => String(n).padStart(2, '0');
    await this.query(`SYS:SET:DATE ${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}`);
    await this.query(`SYS:SET:TIME ${p(date.getHours())}:${p(date.getMinutes())}:${p(date.getSeconds())}`);
    return this.readClock();
  }
  async setLight(on) { await this.query(on ? 'DSP:SET:LIGHT 1' : 'DSP:SET:LIGHT 0'); }
  /// Bildschirminhalt (128 × 128 Pixel, 1 Bit, seitenweise je 8 Zeilen)
  async screen() {
    await this.sendLine('DSP:GET:SCREEN');
    const raw = await this.readBytes(2048);
    try { await this.readLine(2000, 'DSP:GET:SCREEN'); } catch (e) { /* egal */ }
    const px = Array.from({ length: 128 }, () => new Array(128).fill(false));
    for (let page = 0; page < 16; page++) for (let x = 0; x < 128; x++) {
      const b = raw[page * 128 + x];
      for (let bit = 0; bit < 8; bit++) px[page * 8 + bit][x] = ((b >> bit) & 1) === 1;
    }
    return px;
  }

  /// Datei (ETC-Sendeformat) ans Gerät übertragen
  async sendDatabase(text, progress) {
    const all = text.replace(/\r\n/g, '\n').split('\n').map((l) => l.trim()).map((l) => (l.startsWith('\uFEFF') ? l.slice(1) : l));
    const end = all.findIndex((l) => l.toUpperCase() === XML_END);
    if (end < 0) throw errIO('Sendedatei endet nicht mit ' + XML_END);
    const lines = all.slice(0, end + 1);
    this.log('→ XML:SET:DATABASE');
    await this.writeRaw('XML:SET:DATABASE\r\n');
    for (let n = 0; n < lines.length; n++) {
      await this.writeRaw(lines[n] + '\n');
      if (n % 20 === 0 && progress) progress(n / lines.length);
    }
    if (progress) progress(1);
    this.log(`→ ${lines.length} Zeilen gesendet`);
    try { await this.writeRaw(XML_END + '\n'); } catch (e) { /* weiter */ }
    let tries200 = 0;
    const deadline = Date.now() + 20000;
    while (Date.now() < deadline) {
      let answer;
      try { answer = await this.readLine(Math.max(1000, deadline - Date.now()), 'Quittung'); } catch (e) { break; }
      this.log('← ' + answer);
      const code = answer.split(';')[0].trim();
      if (code === '0') return true;
      if (code === '200' || code === '') { tries200++; if (tries200 >= 3) break; await sleep(1000); continue; }
      if (!isNaN(parseInt(code, 10))) throw errDevice(code, 'XML:SET:DATABASE');
    }
    this.log('Keine Quittung vom Gerät innerhalb von 20 s – bitte im Gerät prüfen, ob die Struktur angekommen ist.');
    return false;
  }
}

async function withLink(port, log, fn) {
  const link = new DeviceLink(port, log);
  await link.open();
  try { return await fn(link); } finally { await link.close(); }
}

// ---------------------------------------------------------------- DeviceSync
const docsDir = () => { try { return require('electron').app.getPath('documents'); } catch (e) { return path.join(os.homedir(), 'Documents'); } };
const baseDir = () => path.join(docsDir(), 'Prüfprotokoll', 'Transfer', 'Profitest_M');
const receiveDir = () => path.join(baseDir(), 'Receive', 'Database');
const sendDir = () => path.join(baseDir(), 'Send', 'Database');
/// Transfer-Ordner einer ETC-Installation (zusätzliche Quellen für bewährte Sendedateien und Gerätedaten)
function etcTransferDirs() {
  const c = [];
  const rel = path.join('Gossen-Metrawatt', 'Electric Testing Center', 'Transfer', 'Profitest_M');
  for (const env of ['ProgramFiles(x86)', 'ProgramFiles', 'ProgramData', 'PUBLIC']) if (process.env[env]) c.push(path.join(process.env[env], rel));
  c.push(path.join(process.env.PUBLIC || 'C:\\Users\\Public', 'Documents', rel));
  c.push(path.join(docsDir(), rel));
  c.push(path.join(os.homedir(), 'Desktop', 'ETC', 'ETC Windows ', rel));
  for (const r of require('./etc').roots()) c.push(path.join(r, 'Transfer', 'Profitest_M'));
  const own = S('dev.etcTransfer'); if (own) c.unshift(own);
  return [...new Set(c)].filter((d) => fs.existsSync(d));
}

function fileName(id) {
  const d = new Date(), p = (n) => String(n).padStart(2, '0');
  const clean = (s) => String(s || '').replace(/[^A-Za-z0-9.\-]/g, '_');
  return `DB_${clean(id.orderno)}_${clean(id.serialno)}_${clean(id.firmware)}_${p(d.getDate())}-${p(d.getMonth() + 1)}-${d.getFullYear()}_${p(d.getHours())}-${p(d.getMinutes())}-${p(d.getSeconds())}.xml`;
}
function save(text, dir, name, encoding) {
  fs.mkdirSync(dir, { recursive: true });
  const f = path.join(dir, name);
  const body = encoding === 'utf8' ? Buffer.concat([Buffer.from([0xEF, 0xBB, 0xBF]), Buffer.from(text, 'utf8')]) : iconv.encode(text, 'win1252');
  const tmp = f + '.tmp'; fs.writeFileSync(tmp, body); fs.renameSync(tmp, f);
  return f;
}
function newestXml(dirs) {
  let best = null, bt = -1;
  for (const d of dirs) {
    let names = []; try { names = fs.readdirSync(d); } catch (e) { continue; }
    for (const n of names) {
      if (!n.toLowerCase().endsWith('.xml')) continue;
      const f = path.join(d, n); let t = 0; try { t = fs.statSync(f).mtimeMs; } catch (e) { continue; }
      if (t > bt) { bt = t; best = f; }
    }
  }
  return best;
}

async function readIdentChecked(port, log) {
  const ident = await withLink(port, log, (l) => l.readIdent());
  log('Gerät: ' + ident.summary);
  if (!ident.type.toUpperCase().includes('PROFITEST'))
    throw errIO(`Angeschlossen ist „${ident.type}“ – diese App unterstützt den PROFITEST M (MBASE/MTECH/MPRO/MXTRA).`);
  return ident;
}

/// Wie ETC „Daten empfangen“: Kennung lesen, dann XML:GET:ALL
async function download(port, log, progress) {
  const ident = await readIdentChecked(port, log);
  const xml = await withLink(port, log, (l) => l.receiveXML('XML:GET:ALL', progress));
  const file = save(xml, receiveDir(), fileName(ident), 'win1252');
  log('Gespeichert: ' + file);
  return { ident, file };
}

async function downloadSequences(port, log) {
  return withLink(port, log, async (l) => {
    const ident = await l.readIdent();
    const xml = await l.receiveXML('XML:GET:SEQUENCES');
    const f = save(xml, path.join(baseDir(), 'Receive', 'Sequences'), 'SEQ' + fileName(ident).slice(2), 'win1252');
    log('Sequenzen gespeichert: ' + path.basename(f));
    return f;
  });
}

// Regeln nach Bestellnummer und Firmware
const version = (s) => String(s).split('.').map((x) => parseInt(x, 10) || 0).concat([0, 0, 0]);
function less(a, b) { const x = version(a), y = version(b); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] < y[i]; return false; }
const mtech = ['M520O', 'M520M', 'M520O-Y'], mxtraOld = ['M520N', 'M520P', 'M520P-Y'];
const xtraFamily = ['M520P', 'M520N', 'M520R', 'M520S', 'M520T', 'M520U', 'M520V'];
function sendingAllowed(i, withMeasurements) {
  if (mtech.includes(i.orderno) && less(i.firmware, '2.17')) return `Senden erst ab Firmware 2.17 möglich (Gerät: ${i.firmware}).`;
  if (mxtraOld.includes(i.orderno) && less(i.firmware, '1.11')) return `Senden erst ab Firmware 1.11 möglich (Gerät: ${i.firmware}).`;
  if (withMeasurements && less(i.firmware, '01.01.00')) return 'Struktur mit Messwerten erst ab Firmware 01.01.00.';
  return null;
}
function shouldSetListIndices(i) {
  if (['M520O', 'M520M'].includes(i.orderno) && less(i.firmware, '2.19.3')) return true;
  if (xtraFamily.includes(i.orderno)) return less(i.firmware, '1.14.13');
  return false;
}
const canSendSequences = (i) => ['M520P', 'M520N', 'M520R', 'M520S', 'M520U', 'M520V'].includes(i.orderno);

/// Letzte von ETC (oder dieser App) gesendete Datei als Vorlage für CONFIG/Sequenzen
function sendTemplate() {
  const own = S('dev.vorlage');
  if (own && fs.existsSync(own)) return own;
  return newestXml([sendDir()].concat(etcTransferDirs().map((d) => path.join(d, 'Send', 'Database'))));
}
function latestDeviceFile() {
  const dirs = [receiveDir()];
  for (const d of etcTransferDirs()) dirs.push(path.join(d, 'Receive', 'Database'));
  dirs.push(sendDir());
  for (const d of etcTransferDirs()) dirs.push(path.join(d, 'Send', 'Database'));
  return newestXml(dirs);
}

// Auswahllisten
const editableIDs = [24, 64, 9, 46, 58, 59, 60, 61, 62, 63];
function sllSaved(id) { const v = S('sll.' + id); return Array.isArray(v) ? v : null; }
function loadLists() {
  const f = latestDeviceFile(); if (!f) return [];
  let root; try { root = X.parseFile(f).documentElement; } catch (e) { return []; }
  const sl = X.el(root, 'SELECTIONLISTS'); if (!sl) return [];
  const out = [];
  for (const l of X.els(sl, 'SELECTIONLIST')) {
    const id = parseInt(X.attr(l, 'id') || '', 10);
    if (!editableIDs.includes(id)) continue;
    const items = X.els(l, 'LISTITEM');
    const count = parseInt(X.attr(l, 'count') || '', 10); const cnt = isNaN(count) ? items.length : count;
    const mx = parseInt(X.attr(l, 'max') || '', 10); const max = isNaN(mx) ? 70 : mx;
    let texts = items.map((i) => X.attr(i, 'txt') || '');
    const saved = sllSaved(id); if (saved) texts = saved;
    out.push({ id, title: X.attr(l, 'txt') || 'Liste ' + id, items: texts, idWidth: items[0] ? (X.attr(items[0], 'id') || '').length : 1,
      maxCount: max, maxChars: parseInt(X.attr(l, 'txtsize') || '', 10) || 63, fixedSlots: cnt === max });
  }
  return out.sort((a, b) => editableIDs.indexOf(a.id) - editableIDs.indexOf(b.id));
}
function applyList(l) {
  const id = parseInt(X.attr(l, 'id') || '', 10);
  const texts = sllSaved(id);
  if (!editableIDs.includes(id) || !texts) return;
  const old = X.els(l, 'LISTITEM');
  const width = old[0] ? (X.attr(old[0], 'id') || '').length || 1 : 1;
  const start = old[0] ? parseInt(X.attr(old[0], 'id') || '1', 10) || 1 : 1;
  const maxChars = parseInt(X.attr(l, 'txtsize') || '', 10) || 63;
  for (const o of old) l.removeChild(o);
  texts.forEach((t, i) => {
    const e = l.ownerDocument.createElement('LISTITEM');
    e.setAttribute('id', String(start + i).padStart(width, '0'));
    e.setAttribute('txt', String(t).slice(0, maxChars));
    l.appendChild(e);
  });
  if (l.hasAttribute('count')) l.setAttribute('count', String(texts.length));
  const sel = parseInt(X.attr(l, 'selected') || '', 10);
  if (!isNaN(sel) && sel >= texts.length) l.setAttribute('selected', '0');
}
function sequences() {
  const f = latestDeviceFile(); if (!f) return [];
  let root; try { root = X.parseFile(f).documentElement; } catch (e) { return []; }
  const seqs = X.el(root, 'SEQUENCES'); if (!seqs) return [];
  return X.els(seqs, 'SEQUENCE').map((s) => ({ name: X.attr(s, 'txt') || '', steps: X.kids(s).map((st) => {
    const type = X.attr(st, 'type') || '';
    const txt = (X.attr(st, 'txt') || '').replace(/ {2,}/g, ' ');
    const kind = st.nodeName === 'SEQSTEPMEASUREMENT' ? 'Messung' : (st.nodeName === 'SEQSTEPREPORT' ? type : st.nodeName);
    return `${kind}: ${txt}`;
  }) }));
}

const deviceAttributes = {
  RCD: ['dbno', 'id', 'txt', 'nominalcurrent', 'nominalfaultcurrent', 'type', 'characteristic'],
  CIRCUIT: ['dbno', 'id', 'txt', 'typeofconduction', 'numberofconduction', 'crosssection', 'characteristic', 'nominalcurrent'],
  ELECTRICALEQUIPMENT: ['dbno', 'id', 'txt', 'type', 'typeofconduction', 'numberofconduction', 'location', 'crosssection'],
};
/// Nur die Attribute, die der PROFITEST M kennt, in der Reihenfolge, in der ETC sie sendet (PE-Querschnitt geht nie mit)
function restrictToDevice(e) {
  if (Core.isRecord(e.nodeName)) return;
  const keys = deviceAttributes[e.nodeName] || ['dbno', 'id', 'txt'];
  const old = {}; for (const [k, v] of X.attrs(e)) if (!(k in old)) old[k] = v;
  X.setAttrs(e, keys.map((k) => [k, old[k] != null ? old[k] : '']));
  for (const c of X.kids(e)) restrictToDevice(c);
}

/// Werte an die Listen des Geräts angleichen
function harmonize(db, sl) {
  const byID = {};
  for (const l of X.els(sl, 'SELECTIONLIST')) byID[X.attr(l, 'id') || ''] = l;
  const items = (l) => X.els(l, 'LISTITEM').map((i) => X.attr(i, 'txt') || '');
  const warnings = [], added = [];
  const warn = (w) => { if (!warnings.includes(w)) warnings.push(w); };
  const walk = (e) => {
    for (const c of Catalog.checks) {
      if (c.tag !== e.nodeName) continue;
      const v = X.attr(e, c.attr); const list = byID[c.list];
      if (!v || !list) continue;
      const t = Catalog.deviceText(v, items(list));
      if (t != null) { e.setAttribute(c.attr, t); continue; }
      const maxCount = parseInt(X.attr(list, 'max') || '', 10) || 0;
      const lis = X.els(list, 'LISTITEM'), count = lis.length;
      const obj = X.attr(e, 'txt') || '';
      if (Catalog.extendable.has(c.list) && count < maxCount) {
        const ids = lis.map((i) => X.attr(i, 'id')).filter((x) => x != null);
        const width = ids.length ? ids[0].length : 1;
        let next = String(Math.max(0, ...ids.map((x) => parseInt(x, 10)).filter((x) => !isNaN(x))) + 1);
        if (c.list === '0' || c.list === '11') {
          const num = parseInt(v.replace(/\D/g, ''), 10);
          if (!(num > 0) || ids.includes(String(num))) { warn(`${c.label} „${v}“ (${obj})`); continue; }
          next = String(num);
          if (c.list === '0') e.setAttribute(c.attr, num + 'mA');
        }
        if (c.list === '10') {
          const num = Core.dbl(v.replace(/,/g, '.')); const idv = num != null ? num * 10 : -1;
          if (!(num > 0) || idv !== Math.round(idv) || ids.includes(String(Math.round(idv)))) { warn(`${c.label} „${v}“ (${obj})`); continue; }
          next = String(Math.round(idv));
        }
        const item = list.ownerDocument.createElement('LISTITEM');
        const txtMax = parseInt(X.attr(list, 'txtsize') || '', 10) || 63;
        item.setAttribute('id', next.padStart(width, '0'));
        item.setAttribute('txt', String(X.attr(e, c.attr) || v).slice(0, txtMax));
        list.appendChild(item);
        if (list.hasAttribute('count')) list.setAttribute('count', String(count + 1));
        added.push(`${c.label}: ${v}`);
      } else warn(`${c.label} „${v}“ (${obj})`);
    }
    for (const k of X.kids(e)) walk(k);
  };
  for (const c of X.kids(db)) walk(c);
  return { warnings, added };
}

/// Sendedatei im Format von ETC 1.50 erzeugen
function buildSendFileReport(customers, backup, template, includeMeasurements = false, holdSequences = true) {
  const dRoot = X.parseFile(backup).documentElement, tRoot = X.parseFile(template).documentElement;
  const dDB = X.el(dRoot, 'DATABASE');
  if (!dRoot || !tRoot || !dDB) throw new Error('Die Sicherung vom Gerät ist unvollständig. Hochladen abgebrochen.');
  const seqNames = (r) => { const s = X.el(r, 'SEQUENCES'); return s ? X.els(s, 'SEQUENCE').map((q) => X.attr(q, 'txt') || '') : []; };
  const devSeq = seqNames(dRoot), tplSeq = seqNames(tRoot);
  if (holdSequences && devSeq.join('\u0001') !== tplSeq.join('\u0001') && devSeq.length)
    throw new Error(`Die Prüfsequenzen im Gerät (${devSeq.join(', ')}) weichen von der Vorlage ab (${tplSeq.join(', ')}). Hochladen abgebrochen, damit keine Sequenzen verloren gehen.`);

  const doc = ETCF.newDoc('PROFITEST_M');
  const root = doc.documentElement;
  const d = new Date(), p = (n) => String(n).padStart(2, '0');
  const date = `${p(d.getDate())}.${p(d.getMonth() + 1)}.${d.getFullYear()} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
  for (const [k, v] of [['version', ''], ['date', date], ['language', 'German'], ['country', ''], ['etcversion', '01.50.00']]) root.setAttribute(k, v);

  const td = X.el(dRoot, 'TESTDEVICE');
  if (td) {
    const e = doc.createElement('TESTDEVICE');
    for (const k of ['manufacturer', 'type', 'orderno', 'serialno', 'firmware', 'hardware', 'calibdate', 'protocol', 'adjustmentdate', 'recalibdate', 'xml'])
      e.setAttribute(k, X.attr(td, k) || '');
    root.appendChild(e);
  }
  for (const name of ['TESTDEVICELIST', 'CONFIG']) { const e = X.el(tRoot, name); if (e) root.appendChild(doc.importNode(e, true)); }

  const sl = doc.createElement('SELECTIONLISTS');
  for (const k of ['version', 'level', 'size', 'language', 'country']) sl.setAttribute(k, '');
  const lists = [];
  const dsl = X.el(dRoot, 'SELECTIONLISTS');
  for (const l of dsl ? X.els(dsl, 'SELECTIONLIST') : []) {
    if ((X.attr(l, 'editable') || '').toLowerCase() !== 'true') continue;
    const c = doc.importNode(l, true);
    c.setAttribute('editable', 'True');
    applyList(c);
    lists.push([parseInt(X.attr(l, 'id') || '', 10) || 0, c]);
  }
  const have = new Set(lists.map((x) => x[0]));
  const tsl = X.el(tRoot, 'SELECTIONLISTS');
  for (const l of tsl ? X.els(tsl, 'SELECTIONLIST') : []) {
    const id = parseInt(X.attr(l, 'id') || '', 10) || 0;
    if (!have.has(id) && (X.attr(l, 'txt') || '').startsWith('Sequenz')) lists.push([id, doc.importNode(l, true)]);
  }
  lists.sort((a, b) => a[0] - b[0]).forEach(([, l]) => sl.appendChild(l));
  root.appendChild(sl);

  const db = ETCF.databaseElement(doc, customers, X.attrs(dDB), includeMeasurements);
  for (const c of X.kids(db)) restrictToDevice(c);
  const { warnings, added } = harmonize(db, sl);
  root.appendChild(db);

  const seq = X.el(tRoot, 'SEQUENCES');
  if (holdSequences && seq) root.appendChild(doc.importNode(seq, true)); else root.appendChild(doc.createElement('SEQUENCES'));
  root.appendChild(doc.createElement('METADATA'));
  const text = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n' + X.serialize(root, 0, 'etc', '\r\n');
  return { text, warnings, added };
}

function precheck(customers) {
  const dev = latestDeviceFile(), tpl = sendTemplate();
  if (!dev || !tpl) return null;
  try { const r = buildSendFileReport(customers, dev, tpl, false, false); return { warnings: r.warnings, added: r.added }; } catch (e) { return null; }
}

/// Ablauf wie ETC „Struktur senden“ – mit vollständiger Sicherung vorher
async function upload(customers, port, withMeasurements, log, progress) {
  const template = sendTemplate();
  if (!template) throw new Error('Keine Vorlage für das Sendeformat gefunden. Benötigt wird eine von ETC gesendete Datei (Transfer/Profitest_M/Send/Database). In den Einstellungen unter „Prüfgerät“ kann sie ausgewählt werden.');
  log('Vorlage: ' + path.basename(template));
  const ident = await readIdentChecked(port, log);
  const why = sendingAllowed(ident, withMeasurements);
  if (why) throw errIO(why);

  const backup = await download(port, log);
  log('Sicherung vor dem Schreiben: ' + path.basename(backup.file));

  const report = buildSendFileReport(customers, backup.file, template, withMeasurements, canSendSequences(ident));
  for (const a of report.added) log('Neu in der Geräteliste: ' + a);
  for (const w of report.warnings) log('Hinweis – Gerät kennt diesen Wert nicht: ' + w);
  const sent = save(report.text, sendDir(), fileName(ident), 'utf8');

  await withLink(port, log, async (l) => {
    await l.setTextMode();
    log('Sprache im Gerät: ' + (await l.readCulture()));
    await l.announceDatabaseTransfer();
  });
  await withLink(port, log, (l) => l.sendDatabase(report.text, progress));
  log('Geschrieben: ' + path.basename(sent));

  if (shouldSetListIndices(ident)) {
    let root = null; try { root = X.parseFile(backup.file).documentElement; } catch (e) { root = null; }
    const dsl = root && X.el(root, 'SELECTIONLISTS');
    if (dsl) await withLink(port, log, async (l) => {
      for (const li of X.els(dsl, 'SELECTIONLIST')) {
        if ((X.attr(li, 'editable') || '').toLowerCase() !== 'true') continue;
        const id = X.attr(li, 'id') || '';
        if (id === '54' || id === '15') continue;
        try { await l.setSelectionIndex(id, X.attr(li, 'selected') || '0'); } catch (e) { /* weiter */ }
      }
    });
  }
  return { backup: backup.file, sent };
}

module.exports = {
  XML_END, FORBIDDEN, errorText, ports, deviceName, DeviceLink, withLink,
  baseDir, receiveDir, sendDir, etcTransferDirs, fileName, download, downloadSequences, readIdentChecked,
  less, sendingAllowed, shouldSetListIndices, canSendSequences, sendTemplate, latestDeviceFile,
  editableIDs, loadLists, applyList, sequences, restrictToDevice, harmonize, buildSendFileReport, precheck, upload,
};
