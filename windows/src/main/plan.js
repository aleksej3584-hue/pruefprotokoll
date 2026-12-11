// Verteiler aus Foto oder Schaltplan einlesen (PlanImport.swift, PlanLocalAI.swift)
// Claude (Internet, API-Schlüssel) oder Ollama (lokal, kostenlos). Ergebnis ist ein Vorschlag, der vor der Übernahme geprüft wird.
const fs = require('fs');
const path = require('path');
const { nativeImage, safeStorage, app } = require('electron');
const { spawn } = require('child_process');
const Core = require('../shared/core');
const S = Core.S;

const prompt = `Du hilfst einem Elektriker, die Prüfstruktur eines Verteilers für ein Prüfprotokoll nach DIN VDE 0100-600 anzulegen (Software wie Gossen Metrawatt ETC für den PROFITEST). Du bekommst ein Foto eines Verteilers (Reiheneinbaugeräte auf Hutschiene, ggf. Beschriftungsstreifen) oder einen Schaltplan/Stromlaufplan/Übersichtsschaltplan.

Lies daraus ab:
1. Zuleitung des Verteilers (Leitungsart, Aderzahl, Querschnitt mm², reduzierter PE falls angegeben, Vorsicherung mit Charakteristik und Nennstrom). Nur wenn erkennbar, sonst vorhanden=false.
2. Alle FI-Schalter/RCDs und FI/LS (RCBO): Bezeichnung (z. B. "-F1" oder Beschriftung), Typ (AC, A, F, B, B+ …; das Typ-A-Symbol ist eine Sinuswelle mit pulsierendem Halbwellensymbol), IΔN in mA (0,03 A = 30), Nennstrom In in A, Art (RCD, RCD Selektiv bei S-Symbol, RCBO bei kombiniertem FI/LS), Polzahl 2 oder 4.
3. Alle Leitungsschutzschalter/Sicherungen als Stromkreise, von links nach rechts bzw. in Plan-Reihenfolge: Nr. (fortlaufend ab 1 oder die Betriebsmittelkennzeichnung wie F3 → 3), Bezeichnung (Beschriftung, z. B. "Küche Steckdosen"), Charakteristik (B/L, C/G, D, K, Z oder gL/gG …), Nennstrom in A, Leitung (z. B. NYM-J), Aderzahl, Querschnitt (z. B. 1,5). fi = Index (ab 0) des FI in der rcds-Liste, hinter dem der Stromkreis liegt (auf Fotos meist: die LS rechts neben einem FI bis zum nächsten FI, über die Kammschiene verbunden), −1 wenn direkt am Verteiler. Bei einem RCBO: lege ihn als FI an und zusätzlich einen Stromkreis mit fi auf diesen FI.

Regeln: Erfinde nichts. Was nicht lesbar ist, bleibt ein leerer String. Leitungsdaten stehen auf Fotos meist nicht – dann leer lassen. Setze unsicher=true, wenn du einen Wert erschlossen oder schlecht lesbar gelesen hast. Zahlen deutsch mit Komma (1,5). Nenne in hinweise kurz, was unklar war oder geprüft werden sollte (z. B. "FI-Typ nur am Symbol erkannt").`;

const str = () => ({ type: 'string' });
const schema = {
  type: 'object', additionalProperties: false,
  properties: {
    zuleitung: { type: 'object', additionalProperties: false,
      properties: { vorhanden: { type: 'boolean' }, leitung: str(), adern: str(), querschnitt: str(), pe: str(), char: str(), inenn: str() },
      required: ['vorhanden', 'leitung', 'adern', 'querschnitt', 'pe', 'char', 'inenn'] },
    rcds: { type: 'array', items: { type: 'object', additionalProperties: false,
      properties: { bezeichnung: str(), typ: str(), idn: str(), inenn: str(), art: str(), pole: str(), unsicher: { type: 'boolean' } },
      required: ['bezeichnung', 'typ', 'idn', 'inenn', 'art', 'pole', 'unsicher'] } },
    stromkreise: { type: 'array', items: { type: 'object', additionalProperties: false,
      properties: { nr: str(), bezeichnung: str(), char: str(), inenn: str(), leitung: str(), adern: str(), querschnitt: str(), fi: { type: 'integer' }, unsicher: { type: 'boolean' } },
      required: ['nr', 'bezeichnung', 'char', 'inenn', 'leitung', 'adern', 'querschnitt', 'fi', 'unsicher'] } },
    hinweise: { type: 'array', items: str() },
  },
  required: ['zuleitung', 'rcds', 'stromkreise', 'hinweise'],
};

// ---------------------------------------------------------------- Normalisieren (PlanNormalize)
const { Catalog } = Core;
function number(s) { const m = /\d+(\.\d+)?/.exec(String(s).replace(/,/g, '.')); return m ? parseFloat(m[0]) : null; }
function pick(v, list, numeric = true) {
  const s = String(v || '').trim();
  if (!s || list.includes(s)) return s;
  const ci = list.find((x) => x.toLowerCase() === s.toLowerCase()); if (ci) return ci;
  if (numeric) { const n = number(s); if (n != null) { const hit = list.find((x) => number(x) === n); if (hit) return hit; } }
  return s;
}
function char(v) {
  const s = String(v || '').trim();
  switch (s.toUpperCase()) {
    case 'B': case 'L': case 'B/L': return 'B/L';
    case 'C': case 'G': case 'C/G': return 'C/G';
    case 'GG': case 'GL': case 'GL/GG': case 'NH': case 'NEOZED': case 'DIAZED': return 'gL/gG <5s';
    default: return pick(s, Catalog.charakteristik, false);
  }
}
function idn(v) {
  const s = String(v || '').toLowerCase().replace(/ /g, '');
  const n = number(s); if (n == null) return v || '';
  const ma = s.includes('ma') || n >= 1 ? n : n * 1000;
  return pick(String(Math.round(ma)), Catalog.rcdIdn);
}
function cable(v) {
  const s = String(v || '').trim(); if (!s) return s;
  const key = s.toUpperCase().replace(/ /g, '');
  const hit = Catalog.leitungsarten.find((x) => x.toUpperCase().replace(/ /g, '') === key); if (hit) return hit;
  if (key === 'NYM') return 'NYM-J';
  if (key === 'NYY') return 'NYY-J';
  return s;
}
function normalize(p) {
  const z = p.zuleitung = Object.assign({ vorhanden: false, leitung: '', adern: '', querschnitt: '', pe: '', char: '', inenn: '' }, p.zuleitung || {});
  z.char = char(z.char); z.inenn = pick(z.inenn, Catalog.nennstrom); z.querschnitt = pick(z.querschnitt, Catalog.querschnitte);
  z.pe = pick(z.pe, Catalog.querschnitte); z.leitung = cable(z.leitung);
  p.rcds = (p.rcds || []).map((r) => Object.assign({ bezeichnung: '', typ: '', idn: '', inenn: '', art: '', pole: '', unsicher: false }, r, { uebernehmen: true }));
  for (const r of p.rcds) {
    r.typ = pick(String(r.typ).toUpperCase() === 'AC' ? 'AC' : r.typ, Catalog.rcdTyp, false);
    r.idn = idn(r.idn); r.inenn = pick(r.inenn, Catalog.rcdIn); r.art = pick(r.art, Catalog.rcdArt, false);
  }
  p.stromkreise = (p.stromkreise || []).map((c) => Object.assign({ nr: '', bezeichnung: '', char: '', inenn: '', leitung: '', adern: '', querschnitt: '', fi: -1, unsicher: false }, c, { uebernehmen: true }));
  for (const c of p.stromkreise) {
    c.char = char(c.char); c.inenn = pick(c.inenn, Catalog.nennstrom); c.querschnitt = pick(c.querschnitt, Catalog.querschnitte);
    c.leitung = cable(c.leitung); if (!(c.fi < p.rcds.length)) c.fi = -1;
  }
  p.hinweise = p.hinweise || [];
  return p;
}

// ---------------------------------------------------------------- Eingabe
function jpegOf(file) {
  let img = nativeImage.createFromPath(file);
  if (img.isEmpty()) throw new Error('Das Bild konnte nicht geöffnet werden (JPEG oder PNG verwenden).');
  const { width, height } = img.getSize();
  const m = Math.max(width, height);
  if (m > 2400) img = img.resize({ width: Math.round(width * 2400 / m), height: Math.round(height * 2400 / m), quality: 'best' });
  let q = 85, data = img.toJPEG(q);
  while (data.length > 3500000 && q > 30) { q -= 15; data = img.toJPEG(q); }
  return data;
}

// ---------------------------------------------------------------- API-Schlüssel (verschlüsselt mit Windows-Anmeldung)
function keyFile(dir) { return path.join(dir, 'claude-schluessel.bin'); }
function loadKey(dir) {
  try {
    const b = fs.readFileSync(keyFile(dir));
    return safeStorage.isEncryptionAvailable() ? safeStorage.decryptString(b) : b.toString('utf8');
  } catch (e) { return ''; }
}
function key(op, k, dir) {
  if (op === 'has') return !!loadKey(dir);
  if (op === 'save') {
    const t = String(k || '').trim();
    if (!t) { try { fs.unlinkSync(keyFile(dir)); } catch (e) { /* egal */ } return false; }
    fs.writeFileSync(keyFile(dir), safeStorage.isEncryptionAvailable() ? safeStorage.encryptString(t) : Buffer.from(t, 'utf8'));
    return true;
  }
  return null;
}

// ---------------------------------------------------------------- Claude
async function claude(file, extra, dir) {
  const apiKey = loadKey(dir);
  if (!apiKey) throw new Error('Kein API-Schlüssel hinterlegt (Einstellungen › Erkennung).');
  const content = [];
  if (/\.pdf$/i.test(file)) content.push({ type: 'document', source: { type: 'base64', media_type: 'application/pdf', data: fs.readFileSync(file).toString('base64') } });
  else content.push({ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: jpegOf(file).toString('base64') } });
  let text = 'Lies den Verteiler aus und gib das Ergebnis im vorgegebenen JSON-Format zurück.';
  if (extra && extra.trim()) text += '\nHinweis des Elektrikers: ' + extra;
  content.push({ type: 'text', text });
  const body = {
    model: S('plan.model') || 'claude-opus-5-5', max_tokens: 16000, system: prompt, fallbacks: 'default',
    output_config: { effort: 'high', format: { type: 'json_schema', schema } },
    messages: [{ role: 'user', content }],
  };
  const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 600000);
  let resp;
  try {
    resp = await fetch('https://api.anthropic.com/v1/messages', { method: 'POST', signal: ctl.signal, body: JSON.stringify(body),
      headers: { 'content-type': 'application/json', 'x-api-key': apiKey, 'anthropic-version': '2026-10-21', 'anthropic-beta': 'server-side-fallback-2026-07-01' } });
  } finally { clearTimeout(t); }
  const raw = await resp.text();
  let json = {}; try { json = JSON.parse(raw); } catch (e) { json = {}; }
  if (resp.status !== 200) {
    const msg = (json.error && json.error.message) || raw;
    if (resp.status === 401) throw new Error('API-Schlüssel ungültig (Einstellungen › Erkennung).');
    if (resp.status === 429) throw new Error('Zu viele Anfragen – bitte kurz warten und erneut versuchen.');
    throw new Error(`Claude-Anfrage fehlgeschlagen (${resp.status}): ${msg}`);
  }
  if (json.stop_reason === 'refusal') throw new Error('Claude hat die Anfrage abgelehnt.');
  if (json.stop_reason === 'max_tokens') throw new Error('Antwort war zu lang und wurde abgeschnitten.');
  const block = (json.content || []).find((b) => b.type === 'text');
  if (!block) throw new Error('Keine verwertbare Antwort erhalten.');
  return normalize(JSON.parse(block.text));
}

// ---------------------------------------------------------------- Ollama (lokal)
const OLLAMA = 'http://127.0.0.1:11434';
const ollamaModel = () => S('plan.ollamaModel') || 'qwen3-vl:8b';
let server = null;
async function ollamaStatus() {
  try {
    const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 2000);
    const r = await fetch(OLLAMA + '/api/tags', { signal: ctl.signal }); clearTimeout(t);
    const j = await r.json();
    const names = (j.models || []).map((m) => m.name);
    const m = ollamaModel(), want = m.includes(':') ? m : m + ':latest';
    return { running: true, hasModel: names.includes(want) || names.includes(m) };
  } catch (e) { return { running: false, hasModel: false }; }
}
function ollamaExe() {
  const c = [];
  if (process.env.LOCALAPPDATA) c.push(path.join(process.env.LOCALAPPDATA, 'Programs', 'Ollama', 'ollama.exe'));
  if (process.env.ProgramFiles) c.push(path.join(process.env.ProgramFiles, 'Ollama', 'ollama.exe'));
  c.push('/usr/local/bin/ollama', '/opt/homebrew/bin/ollama');
  return c.find((f) => fs.existsSync(f)) || null;
}
async function ensureOllama() {
  if ((await ollamaStatus()).running) return;
  const exe = ollamaExe();
  if (!exe) throw new Error('Ollama ist nicht installiert (Einrichtung: Einstellungen › Erkennung).');
  if (!server) {
    server = spawn(exe, ['serve'], { env: Object.assign({}, process.env, { OLLAMA_HOST: '127.0.0.1:11434', OLLAMA_KEEP_ALIVE: '2m', OLLAMA_FLASH_ATTENTION: '1' }), stdio: 'ignore', windowsHide: true });
    app.on('will-quit', () => { if (server) { try { server.kill(); } catch (e) { /* egal */ } server = null; } });
  }
  for (let i = 0; i < 40; i++) { if ((await ollamaStatus()).running) return; await new Promise((r) => setTimeout(r, 250)); }
  throw new Error('Ollama ließ sich nicht starten.');
}
async function ollama(file, extra) {
  if (/\.pdf$/i.test(file)) throw new Error('Das lokale Modell liest nur Bilder. PDF bitte als Bild speichern oder mit Claude erkennen.');
  await ensureOllama();
  const st = await ollamaStatus();
  if (!st.running) throw new Error('Ollama läuft nicht.');
  if (!st.hasModel) throw new Error(`Modell ${ollamaModel()} fehlt. In der Eingabeaufforderung: ollama pull ${ollamaModel()}`);
  let text = 'Lies den Verteiler aus und antworte nur mit JSON im vorgegebenen Format.';
  if (extra && extra.trim()) text += '\nHinweis des Elektrikers: ' + extra;
  const body = { model: ollamaModel(), stream: false, keep_alive: '2m', format: schema, options: { temperature: 0, num_ctx: 16384 },
    messages: [{ role: 'system', content: prompt }, { role: 'user', content: text, images: [jpegOf(file).toString('base64')] }] };
  const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 900000);
  let r; try { r = await fetch(OLLAMA + '/api/chat', { method: 'POST', body: JSON.stringify(body), headers: { 'content-type': 'application/json' }, signal: ctl.signal }); } finally { clearTimeout(t); }
  const raw = await r.text(); let j = {}; try { j = JSON.parse(raw); } catch (e) { j = {}; }
  if (r.status !== 200) throw new Error('Ollama-Fehler: ' + (j.error || raw));
  const content = j.message && j.message.content;
  if (!content) throw new Error('Keine Antwort vom lokalen Modell.');
  let p; try { p = normalize(JSON.parse(content)); } catch (e) { throw new Error('Antwort des lokalen Modells nicht lesbar. Bitte erneut versuchen.'); }
  p.hinweise.unshift(`Erkannt mit dem lokalen Modell ${ollamaModel()} – bitte alle Werte prüfen.`);
  return p;
}

async function recognize(opts, imageDir) {
  const dir = path.dirname(imageDir);
  if (opts.op === 'ollamaStatus') return ollamaStatus();
  if (opts.op === 'preview') { const img = nativeImage.createFromPath(opts.file); return img.isEmpty() ? null : img.resize({ width: Math.min(900, img.getSize().width) }).toDataURL(); }
  return opts.engine === 'ollama' ? ollama(opts.file, opts.extra) : claude(opts.file, opts.extra, dir);
}

module.exports = { recognize, key, normalize, schema, prompt };
