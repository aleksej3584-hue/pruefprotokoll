// Prüfprotokoll für Windows – Hauptprozess (Electron)
// Speicherort wie am Mac: <AppData>\Pruefprotokoll\daten.json und \Bilder (Dateinamen der Fotos sind dieselben)
const { app, BrowserWindow, ipcMain, dialog, shell, nativeImage, protocol, Menu, net } = require('electron');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const Core = require('./shared/core');

const DATA_DIR = process.env.PRUEF_DIR || path.join(app.getPath('appData'), 'Pruefprotokoll');
const DATA_FILE = process.env.PRUEF_DATA || path.join(DATA_DIR, 'daten.json');
const IMAGE_DIR = path.join(DATA_DIR, 'Bilder');
const SETTINGS_FILE = path.join(DATA_DIR, 'einstellungen.json');
const BACKUP_DIR = path.join(DATA_DIR, 'Sicherungen');
const REPO_URL = 'https://github.com/aleksej3584-hue/pruefprotokoll';
app.setPath('userData', path.join(DATA_DIR, 'electron'));
fs.mkdirSync(IMAGE_DIR, { recursive: true });

// Nur ein Fenster: zwei laufende Kopien würden sich gegenseitig daten.json überschreiben
if (!process.env.PP_SHOT && !app.requestSingleInstanceLock()) { app.quit(); process.exit(0); }
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });

/// Tägliche Sicherung von daten.json (die letzten 30 Tage bleiben erhalten)
function dailyBackup() {
  try {
    if (!fs.existsSync(DATA_FILE)) return;
    fs.mkdirSync(BACKUP_DIR, { recursive: true });
    const d = new Date(), p = (n) => String(n).padStart(2, '0');
    const f = path.join(BACKUP_DIR, `daten-${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}.json`);
    if (!fs.existsSync(f)) fs.copyFileSync(DATA_FILE, f);
    const old = fs.readdirSync(BACKUP_DIR).filter((n) => /^daten-\d{4}-\d\d-\d\d\.json$/.test(n)).sort().reverse().slice(30);
    for (const n of old) fs.unlinkSync(path.join(BACKUP_DIR, n));
  } catch (e) { console.error('Sicherung', e); }
}

// ---------------------------------------------------------------- Einstellungen (Schlüssel wie UserDefaults am Mac)
let settings = {};
try { settings = JSON.parse(fs.readFileSync(SETTINGS_FILE, 'utf8')); } catch (e) { settings = {}; }
Object.assign(Core.settings, settings);
function saveSettings() { writeAtomic(SETTINGS_FILE, JSON.stringify(settings, null, 2)); }

function writeAtomic(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, data);
  fs.renameSync(tmp, file);
}

/// JSON wie Swift JSONEncoder [.prettyPrinted, .sortedKeys] (Mac und Windows lesen dieselbe Datei)
function swiftJSON(v, ind = '') {
  const next = ind + '  ';
  if (Array.isArray(v)) return v.length ? '[\n' + v.map((x) => next + swiftJSON(x, next)).join(',\n') + '\n' + ind + ']' : '[\n\n' + ind + ']';
  if (v && typeof v === 'object') {
    const keys = Object.keys(v).filter((k) => v[k] !== undefined && v[k] !== null).sort();
    return keys.length ? '{\n' + keys.map((k) => next + JSON.stringify(k) + ' : ' + swiftJSON(v[k], next)).join(',\n') + '\n' + ind + '}' : '{\n\n' + ind + '}';
  }
  return JSON.stringify(v).replace(/\//g, '\\/');
}
/// Nur Felder, die die Mac-App kennt; Werte in props immer als Text (Swift: [String: String])
function clean(n) {
  const props = {};
  for (const k of Object.keys(n.props || {})) { const v = n.props[k]; if (v != null) props[k] = String(v); }
  return { id: n.id, kind: n.kind, name: n.name || '', props, children: (n.children || []).map(clean), records: n.records || [] };
}
const nodeJSON = (roots) => swiftJSON(roots.map(clean));

function loadRoots() {
  try {
    const raw = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
    return Array.isArray(raw) ? raw.map(Core.normalizeNode) : [];
  } catch (e) { return []; }
}

// ---------------------------------------------------------------- Bilder
const PDF = require('./main/pdf');
function convertImage(p) {
  const img = nativeImage.createFromPath(p);
  return img.isEmpty() ? null : img.toPNG();
}
const ETC = require('./main/etc');
ETC.setCacheDir(DATA_DIR);
const etcLogo = () => ETC.logo();
const pdfEnv = () => ({ imageDir: IMAGE_DIR, convert: convertImage, etcLogo: etcLogo() });

/// Foto richtig verkleinert (max. 2400 px) als JPEG im Bilderordner ablegen
function storeImage(buf, ext) {
  let img = nativeImage.createFromBuffer(buf);
  if (img.isEmpty()) {
    // Format, das Chromium nicht kennt (z. B. HEIC ohne Windows-Erweiterung): unverändert kopieren
    if (!/^(jpe?g|png)$/i.test(ext || '')) return null;
    const name = Core.uuid() + '.' + ext.toLowerCase();
    fs.writeFileSync(path.join(IMAGE_DIR, name), buf);
    return name;
  }
  const { width, height } = img.getSize();
  const m = Math.max(width, height);
  if (m > 2400) img = img.resize({ width: Math.round(width * 2400 / m), height: Math.round(height * 2400 / m), quality: 'best' });
  const name = Core.uuid() + '.jpg';
  fs.writeFileSync(path.join(IMAGE_DIR, name), img.toJPEG(82));
  return name;
}

// ---------------------------------------------------------------- Fenster
let win = null;
protocol.registerSchemesAsPrivileged([{ scheme: 'ppimg', privileges: { standard: true, secure: true, supportFetchAPI: true } }]);

function createWindow() {
  const b = settings['win.bounds'] || {};
  const { screen } = require('electron');
  const onScreen = b.x != null && screen.getAllDisplays().some((d) => { const a = d.workArea; return b.x >= a.x - 50 && b.y >= a.y - 50 && b.x < a.x + a.width - 100 && b.y < a.y + a.height - 100; });
  win = new BrowserWindow({
    width: b.width || 1320, height: b.height || 860, x: onScreen ? b.x : undefined, y: onScreen ? b.y : undefined, minWidth: 1000, minHeight: 640, title: 'Prüfprotokoll', backgroundColor: '#f5f6f8',
    icon: path.join(__dirname, '..', 'resources', 'icon.png'),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, spellcheck: false },
  });
  win.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  win.webContents.setWindowOpenHandler(({ url }) => { if (/^https?:/.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  if (b.max) win.maximize();
  win.on('close', (e) => {
    settings['win.bounds'] = Object.assign(win.getNormalBounds(), { max: win.isMaximized() }); saveSettings();
    if (pendingSave) { e.preventDefault(); flush().then(() => { pendingSave = null; win.close(); }); }
  });
  buildMenu();
}

function buildMenu() {
  const send = (cmd) => () => win && win.webContents.send('menu', cmd);
  const tpl = [
    { label: 'Datei', submenu: [
      { label: 'Neuer Kunde', accelerator: 'CmdOrCtrl+N', click: send('newCustomer') },
      { type: 'separator' },
      { label: 'ETC-Datei importieren …', accelerator: 'CmdOrCtrl+O', click: send('importETC') },
      { label: 'ETC-Datei exportieren (markierter Kunde) …', click: send('exportETC') },
      { label: 'ETC-Datei exportieren (alle Kunden) …', click: send('exportETCAll') },
      { type: 'separator' },
      { label: 'Datenbank exportieren …', click: send('exportDB') },
      { label: 'Datenbank importieren …', click: send('importDB') },
      { label: 'Datenordner öffnen', click: () => shell.openPath(DATA_DIR) },
      { label: 'Sicherungen öffnen', click: () => { fs.mkdirSync(BACKUP_DIR, { recursive: true }); shell.openPath(BACKUP_DIR); } },
      { type: 'separator' },
      { label: 'Einstellungen …', accelerator: 'CmdOrCtrl+,', click: send('settings') },
      { type: 'separator' },
      { role: 'quit', label: 'Beenden' },
    ] },
    { label: 'Bearbeiten', submenu: [
      { role: 'undo', label: 'Rückgängig' }, { role: 'redo', label: 'Wiederholen' }, { type: 'separator' },
      { role: 'cut', label: 'Ausschneiden' }, { role: 'copy', label: 'Kopieren' }, { role: 'paste', label: 'Einfügen' },
      { role: 'selectAll', label: 'Alles auswählen' }, { type: 'separator' },
      { label: 'Duplizieren', accelerator: 'CmdOrCtrl+D', click: send('duplicate') },
      { label: 'Duplizieren ohne Messwerte', click: send('duplicateClean') },
      { type: 'separator' },
      { label: 'Löschen …', accelerator: 'CmdOrCtrl+Delete', click: send('delete') },
    ] },
    { label: 'Ansicht', submenu: [
      { label: 'Zurück', accelerator: 'Alt+Left', click: send('back') },
      { label: 'Eine Ebene höher', accelerator: 'CmdOrCtrl+Up', click: send('up') },
      { label: 'Startseite', accelerator: 'CmdOrCtrl+0', click: send('home') },
      { type: 'separator' },
      { label: 'Suchen', accelerator: 'CmdOrCtrl+F', click: send('search') },
      { type: 'separator' },
      { role: 'zoomIn', label: 'Größer' }, { role: 'zoomOut', label: 'Kleiner' }, { role: 'resetZoom', label: 'Originalgröße' },
      { role: 'togglefullscreen', label: 'Vollbild' },
      { role: 'toggleDevTools', label: 'Entwicklerwerkzeuge' },
    ] },
    { label: 'Gerät', submenu: [
      { label: 'Prüfgerät …', accelerator: 'CmdOrCtrl+G', click: send('device') },
      { type: 'separator' },
      { label: 'Transfer-Ordner öffnen', click: () => { const d = require('./main/device').baseDir(); fs.mkdirSync(d, { recursive: true }); shell.openPath(d); } },
    ] },
    { label: 'Protokoll', submenu: [
      { label: 'Prüfprotokoll als PDF …', accelerator: 'CmdOrCtrl+P', click: send('pdf') },
      { label: 'Barcodeliste als PDF …', click: send('barcodes') },
      { label: 'Messwerte als CSV (Excel) …', click: send('csv') },
      { type: 'separator' },
      { label: 'Kompaktes Protokoll als PDF …', click: send('compact') },
    ] },
    { label: 'Hilfe', submenu: [
      { label: 'Projektseite auf GitHub', click: () => shell.openExternal(REPO_URL) },
      { label: 'Fehler melden …', click: () => shell.openExternal(REPO_URL + '/issues/new/choose') },
      { label: 'Neue Version suchen', click: () => shell.openExternal(REPO_URL + '/releases') },
      { type: 'separator' },
      { label: 'Über Prüfprotokoll', click: () => dialog.showMessageBox(win, {
        type: 'info', title: 'Prüfprotokoll', message: 'Prüfprotokoll ' + app.getVersion(),
        detail: 'Anlagen prüfen und dokumentieren nach DIN VDE 0100-600 – mit dem PROFITEST.\n'
          + 'Inoffizielles Projekt, nicht mit der Gossen Metrawatt GmbH verbunden. Lizenz: GPL-3.0.\n\nDaten: ' + DATA_DIR }) },
    ] },
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(tpl));
}

// ---------------------------------------------------------------- Speichern (verzögert, atomar)
let pendingSave = null, saveTimer = null;
function flush() {
  return new Promise((res) => {
    if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; }
    if (pendingSave != null) { try { writeAtomic(DATA_FILE, nodeJSON(pendingSave)); } catch (e) { console.error(e); } pendingSave = null; }
    res();
  });
}

// ---------------------------------------------------------------- IPC
const h = (name, fn) => ipcMain.handle(name, async (e, ...a) => {
  try { return { ok: true, value: await fn(...a) }; } catch (err) { return { ok: false, error: err && err.message ? err.message : String(err) }; }
});
const safeName = (s) => String(s || '').replace(/[\\/:*?"<>|]/g, '_').trim() || 'Export';
/// Zuletzt benutzter Ordner für Speichern/Öffnen
const lastDir = () => { const d = settings['win.lastDir']; return d && fs.existsSync(d) ? d : app.getPath('documents'); };
const rememberDir = (f) => { if (f) { settings['win.lastDir'] = path.dirname(f); saveSettings(); } };
async function askSave(defaultName, filters) {
  const r = await dialog.showSaveDialog(win, { defaultPath: path.join(lastDir(), safeName(defaultName)), filters });
  if (r.canceled) return null;
  rememberDir(r.filePath);
  return r.filePath;
}
async function askOpen(filters, multi = false) {
  const r = await dialog.showOpenDialog(win, { defaultPath: lastDir(), properties: multi ? ['openFile', 'multiSelections'] : ['openFile'], filters });
  if (r.canceled || !r.filePaths.length) return null;
  rememberDir(r.filePaths[0]);
  return multi ? r.filePaths : r.filePaths[0];
}
const PDF_F = [{ name: 'PDF', extensions: ['pdf'] }];

h('init', () => {
  const Store = new Core.Store(loadRoots());
  const changed = Store.migrate();
  if (changed === 'backup' && fs.existsSync(DATA_FILE)) fs.copyFileSync(DATA_FILE, path.join(DATA_DIR, 'daten-vor-umbenennung.json'));
  if (changed) writeAtomic(DATA_FILE, nodeJSON(Store.roots));
  return { roots: Store.roots, settings, dataDir: DATA_DIR, imageDir: IMAGE_DIR, version: app.getVersion() };
});
h('save', (roots) => {
  pendingSave = roots;
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(flush, 400);
});
h('setting', (k, v) => {
  if (v == null || v === '') delete settings[k]; else settings[k] = v;
  if (v == null || v === '') delete Core.settings[k]; else Core.settings[k] = v;
  saveSettings();
});
h('openPath', (p) => shell.openPath(p));
h('showItem', (p) => shell.showItemInFolder(p));

// ETC / Datenbank
h('importETC', async () => {
  const f = await askOpen([{ name: 'ETC-Datei oder Gerätedaten', extensions: ['etc', 'xml'] }, { name: 'Alle Dateien', extensions: ['*'] }]);
  if (!f) return null;
  const r = require('./main/etcformat').read(f);
  return { file: path.basename(f), nodes: r.nodes, device: r.device };
});
h('readDeviceFile', (f) => { const r = require('./main/etcformat').read(f); return { nodes: r.nodes, device: r.device }; });
h('exportETC', async (customers) => {
  if (!customers.length) throw new Error('Keine Kunden zum Exportieren vorhanden.');
  const f = await askSave(customers.length === 1 ? customers[0].name + '.etc' : 'Datenbank.etc', [{ name: 'ETC-Datei', extensions: ['etc'] }]);
  if (!f) return null;
  require('./main/etcformat').write(customers, f);
  return f;
});
h('exportDB', async (roots) => {
  const f = await askSave('Pruefprotokoll-Datenbank.json', [{ name: 'JSON', extensions: ['json'] }]);
  if (!f) return null;
  writeAtomic(f, nodeJSON(roots));
  return f;
});
h('importDB', async () => {
  const f = await askOpen([{ name: 'JSON', extensions: ['json'] }]);
  if (!f) return null;
  const raw = JSON.parse(fs.readFileSync(f, 'utf8'));
  if (!Array.isArray(raw)) throw new Error('Keine Datenbank der Prüfprotokoll-App.');
  return raw.map(Core.normalizeNode);
});

// PDF / CSV
async function pdfOut(name, write) {
  const f = await askSave(name, PDF_F);
  if (!f) return null;
  await write(f);
  shell.openPath(f);
  return f;
}
h('pdfETC', (c) => { ETC.requireLayout(); return pdfOut(`Prüfprotokoll ${c.name}.pdf`, (f) => PDF.writeETC(c, f, pdfEnv())); });
h('pdfVP', async (v, c, layout) => {
  let ohneTabelle = false;
  const f = await pdfOut(`Verteiler Prüfung ${v.name}.pdf`, async (f) => { ohneTabelle = !(await PDF.writeVP(v, c, f, pdfEnv(), layout)).etcTabelle; });
  return f && ohneTabelle ? { file: f, hinweis: 'Das PDF wurde ohne die ETC-Messwerttabelle erstellt, weil keine ETC-Installation gefunden wurde (Einstellungen › Gerät).' } : f;
});
h('etcStatus', (reload) => { const l = ETC.layout({ reload: !!reload }); return { layout: !!l, quelle: l ? l.quelle : '', logo: !!ETC.logo(), ordner: ETC.roots() }; });
h('pdfBarcodes', (c) => pdfOut(`Barcodeliste ${c.name}.pdf`, (f) => PDF.writeBarcodes(c, f)));
h('pdfCompact', (c) => pdfOut(`Kurzprotokoll ${c.name}.pdf`, (f) => PDF.writeCompact(c, f)));
h('csv', async (c) => {
  const f = await askSave(`Messwerte ${c.name}.csv`, [{ name: 'CSV (Excel)', extensions: ['csv'] }]);
  if (!f) return null;
  fs.writeFileSync(f, Core.csv(c, Core.kindName, Core.ident), 'utf8');
  shell.openPath(f);
  return f;
});

// Bilder
h('pickImages', async (multi) => {
  const fsel = await askOpen([{ name: 'Bilder', extensions: ['jpg', 'jpeg', 'png', 'heic', 'bmp', 'gif', 'webp', 'tif', 'tiff'] }], multi !== false);
  if (!fsel) return [];
  const list = Array.isArray(fsel) ? fsel : [fsel];
  return list.map((p) => storeImage(fs.readFileSync(p), path.extname(p).slice(1))).filter(Boolean);
});
h('addImageFiles', (paths) => paths.map((p) => { try { return storeImage(fs.readFileSync(p), path.extname(p).slice(1)); } catch (e) { return null; } }).filter(Boolean));
h('addImageData', (bytes, ext) => storeImage(Buffer.from(bytes), ext));
h('pickFile', async (filters) => askOpen(filters || [{ name: 'Alle Dateien', extensions: ['*'] }]));
h('pickFolder', async () => { const r = await dialog.showOpenDialog(win, { properties: ['openDirectory'] }); return r.canceled ? null : r.filePaths[0]; });

// Prüfgerät
const Dev = () => require('./main/device');
let devBusy = false;
const devLog = (s) => win && win.webContents.send('devlog', s);
async function devRun(fn) {
  if (devBusy) throw new Error('Es läuft bereits ein Vorgang mit dem Prüfgerät.');
  devBusy = true;
  try { return await fn(devLog); } finally { devBusy = false; }
}
h('devPorts', async () => (await Dev().ports()).map((p) => Object.assign(p, { label: Dev().deviceName(p) })));
h('devIdent', (port) => devRun((log) => Dev().withLink(port, log, async (l) => {
  const i = await l.readIdent();
  log(`${i.manufacturer} ${i.summary}`);
  log(`Kalibriert: ${i.calibdate}, nächste Kalibrierung: ${i.recalibdate}, Datum im Gerät: ${await l.readClock()}`);
  return i;
})));
h('devClock', (port) => devRun((log) => Dev().withLink(port, log, async (l) => { log('Gerätezeit jetzt: ' + await l.setClock()); })));
h('devLight', (port, on) => devRun((log) => Dev().withLink(port, log, (l) => l.setLight(on))));
h('devScreen', (port) => devRun((log) => Dev().withLink(port, log, (l) => l.screen())));
h('devSequences', (port) => devRun((log) => Dev().downloadSequences(port, log)));
h('devDownload', (port) => devRun(async (log) => {
  const d = await Dev().download(port, log);
  const r = require('./main/etcformat').read(d.file);
  return { ident: d.ident, file: d.file, nodes: r.nodes, device: r.device };
}));
h('devPrecheck', (customers) => Dev().precheck(customers));
h('devUpload', (customers, port, withMeasurements) => devRun((log) => Dev().upload(customers, port, withMeasurements, log,
  (v) => win && win.webContents.send('devprogress', v))));
h('devLists', () => Dev().loadLists());
h('devSequenceList', () => Dev().sequences());
h('devTemplate', () => Dev().sendTemplate());
h('devTransfer', () => { const d = Dev().baseDir(); fs.mkdirSync(d, { recursive: true }); shell.openPath(d); return d; });
h('saveScreen', async (pngBytes) => {
  const f = await askSave('Display.png', [{ name: 'PNG', extensions: ['png'] }]);
  if (f) fs.writeFileSync(f, Buffer.from(pngBytes));
  return f;
});

// Schaltplan / Foto einlesen (Claude API oder Ollama)
h('planRecognize', (opts) => require('./main/plan').recognize(opts, IMAGE_DIR));
h('planKey', (op, key) => require('./main/plan').key(op, key, DATA_DIR));

// ---------------------------------------------------------------- Start
app.whenReady().then(() => {
  protocol.handle('ppimg', (req) => {
    const name = decodeURIComponent(new URL(req.url).pathname.replace(/^\/+/, ''));
    const p = path.isAbsolute(name) ? name : path.join(IMAGE_DIR, path.basename(name));
    return net.fetch(pathToFileURL(p).toString());
  });
  dailyBackup();
  createWindow();
  // Selbsttest (nur Entwicklung): PP_SHOT=bild.png [PP_SHOT_JS=…] → Bildschirmfoto und beenden
  if (process.env.PP_SHOT) win.webContents.once('did-finish-load', () => setTimeout(async () => {
    try { if (process.env.PP_SHOT_JS) await win.webContents.executeJavaScript(process.env.PP_SHOT_JS); } catch (e) { console.error('JS', e); }
    await new Promise((r) => setTimeout(r, Number(process.env.PP_SHOT_WAIT || 800)));
    fs.writeFileSync(process.env.PP_SHOT, (await win.webContents.capturePage()).toPNG());
    await flush(); app.exit(0);
  }, 1500));
});
app.on('before-quit', () => { flush(); });
app.on('window-all-closed', () => { flush().then(() => app.quit()); });
