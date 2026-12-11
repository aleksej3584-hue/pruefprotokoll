// Fenster: Prüfgerät (DeviceView.swift), Einstellungen, Auswahllisten, Prüfsequenzen, Displayinhalt
import { useState, useEffect, useRef } from './vendor/hooks.mjs';
import { html, Icon } from './ui.js';

const C = window.Core;
const api = window.api;

const stamp = () => { const d = new Date(), p = (n) => String(n).padStart(2, '0'); return `${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`; };
const devState = { log: [], ident: null, port: '' };

export function DeviceDialog({ close, app, rerender, mut, alertBox, confirmBox, customerOf, select }) {
  const [, tick] = useState(0);
  const re = () => tick((x) => x + 1);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(null);
  const logRef = useRef();
  const append = (s) => { devState.log.push(`${stamp()}  ${s}`); re(); };
  const ports = app.ports;
  if (!ports.some((p) => p.path === devState.port)) devState.port = ports.length ? ports[0].path : '';
  const port = devState.port, connected = !!port;
  const cust = customerOf(app.sel);

  useEffect(() => {
    const off1 = api.on('devlog', (s) => append(s));
    const off2 = api.on('devprogress', (v) => setProgress(v));
    if (app.pendingUpload) {
      const c = app.store.node(app.pendingUpload); app.pendingUpload = null;
      if (c) { if (port) setTimeout(() => upload(c), 50); else append('Kein Prüfgerät gefunden. Gerät anschließen, dann „Ins Gerät schreiben“ drücken.'); }
    }
    return () => { off1(); off2(); };
  }, []);
  useEffect(() => { if (logRef.current) logRef.current.scrollTop = 1e9; });

  async function run(title, fn) {
    if (!port) { append('Kein Prüfgerät gefunden. USB-Kabel stecken und Gerät einschalten.'); return null; }
    setBusy(true); append(title);
    try { return await fn(); } catch (e) { append('FEHLER: ' + e.message); return null; } finally { setBusy(false); setProgress(null); }
  }
  const readIdent = () => run('Geräteinfo lesen …', async () => { devState.ident = await api.call('devIdent', port); re(); });
  const setClock = () => run('Uhr des Prüfgeräts stellen …', () => api.call('devClock', port));
  const light = (on) => run(on ? 'Displaybeleuchtung an' : 'Displaybeleuchtung aus', () => api.call('devLight', port, on));
  const screen = () => run('Displayinhalt holen …', async () => { const px = await api.call('devScreen', port); app.modal = { type: 'screen', pixels: px, back: 'device' }; rerender(); });
  const saveSeq = () => run('Prüfsequenzen sichern …', () => api.call('devSequences', port));
  async function download() {
    const d = await run('Daten vom Prüfgerät holen …', () => api.call('devDownload', port));
    if (!d) return;
    devState.ident = d.ident;
    try {
      const results = mut(() => app.store.importDevice({ nodes: d.nodes, device: d.device }));
      const lines = [];
      for (const m of results) {
        lines.push(m.createdCustomer ? `Neu angelegt: „${m.customer}“ mit ${m.measurements} Messungen.`
          : `In „${m.customer}“ übernommen: ${m.measurements} Messungen, ${m.newObjects} neue Einträge.`);
        const k = app.store.roots.find((r) => r.name === m.customer); if (k) { app.sel = k.id; }
      }
      const msg = lines.join('\n');
      append(msg); rerender();
      alertBox('Daten vom Prüfgerät übernommen', msg + '\n\nVorhandene Kunden und Verteiler werden aktualisiert, nicht doppelt angelegt.');
    } catch (e) { append('FEHLER beim Einlesen: ' + e.message); }
  }
  async function upload(c) {
    let text = 'Im nächsten Schritt werden die Daten zum Gerät übertragen. Alle Datenstrukturen des Gerätes werden gelöscht und durch diese ersetzt (wie bei ETC).\n\n'
      + '„Nur Struktur“: Verteiler, FI und Stromkreise – die Messwerte im Gerät gehen verloren.\n„Mit Messwerten“: die Messwerte aus dem Programm werden mitgeschickt.\n\n'
      + 'Vorher wird immer eine vollständige Sicherung vom Gerät unter Dokumente\\Prüfprotokoll\\Transfer abgelegt.';
    let pc = null; try { pc = await api.call('devPrecheck', [c]); } catch (e) { pc = null; }
    if (pc) {
      if (pc.added.length) text += '\n\nWird in die Geräteliste aufgenommen:\n• ' + pc.added.slice(0, 12).join('\n• ');
      if (pc.warnings.length) {
        text += '\n\nAchtung – diese Werte kennt das Gerät nicht (es misst evtl. mit falschem Grenzwert):\n• ' + pc.warnings.slice(0, 12).join('\n• ');
        if (pc.warnings.length > 12) text += `\n• … und ${pc.warnings.length - 12} weitere`;
      }
    }
    const r = await confirmBox(`„${c.name}“ ins Prüfgerät schreiben?`, text, [['Nur Struktur'], ['Mit Messwerten'], ['Abbrechen']]);
    app.modal = { type: 'device' }; rerender();
    if (r === 2 || r == null) return;
    const withM = r === 1;
    await run(withM ? 'Struktur mit Messwerten ins Gerät schreiben …' : 'Struktur ins Gerät schreiben …', async () => {
      const res = await api.call('devUpload', [c], port, withM);
      append('Fertig. Sicherung: ' + res.backup.split(/[\\/]/).pop());
    });
  }
  const portInfo = ports.find((p) => p.path === port);
  const i = devState.ident;
  return html`<div class="overlay"><div class="modal" style="width:660px">
    <div class="hstack">
      <span class="kind" style=${{ width: '40px', height: '40px', borderRadius: '10px', background: connected ? 'var(--green)' : 'var(--gray)' }}><${Icon} n="cable" /></span>
      <div class="grow"><h2>Prüfgerät</h2><div class="muted s12">${connected ? (i ? `${i.type} · Serien-Nr. ${i.serialno}` : (portInfo ? `${portInfo.label} (${portInfo.path})` : 'verbunden'))
        : 'Nicht verbunden – PROFITEST per USB anschließen und einschalten'}</div></div>
      <button class="btn" disabled=${busy} onClick=${close}>Fertig</button>
    </div>
    <div class="hstack">
      <button class="big" disabled=${!connected || busy} onClick=${download}><span class="ic" style="background:var(--green)"><${Icon} n="down" size="20" /></span>
        <div><b>Vom Gerät holen</b><div class="muted small">Alle Messwerte ins Programm übernehmen</div></div></button>
      <button class="big" disabled=${!connected || busy || !cust} onClick=${() => cust && upload(cust)}><span class="ic" style="background:var(--blue)"><${Icon} n="up" size="20" /></span>
        <div><b>Ins Gerät schreiben</b><div class="muted small">${cust ? `Struktur „${cust.name}“ senden` : 'Zuerst links einen Kunden wählen'}</div></div></button>
    </div>
    ${busy ? html`<div class="vstack" style="gap:4px">${progress != null ? html`<progress value=${progress} max="1"></progress>` : html`<progress></progress>`}
      <div class="muted s12" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${devState.log[devState.log.length - 1] || ''}</div></div>` : null}
    <details><summary>Weitere Funktionen</summary><div class="vstack" style="gap:8px;margin-top:8px">
      <div class="hstack wrap" style="gap:6px">
        <button class="btn sm" disabled=${!connected || busy} onClick=${readIdent}><${Icon} n="info" /> Geräteinfo</button>
        <button class="btn sm" disabled=${!connected || busy} onClick=${setClock}><${Icon} n="clock" /> Uhr stellen</button>
        <button class="btn sm" disabled=${!connected || busy} onClick=${screen}><${Icon} n="display" /> Display ansehen</button>
        <button class="btn sm" disabled=${!connected || busy} onClick=${() => light(true)}>Licht an</button>
        <button class="btn sm" disabled=${!connected || busy} onClick=${() => light(false)}>Licht aus</button></div>
      <div class="hstack wrap" style="gap:6px">
        <button class="btn sm" onClick=${() => { app.modal = { type: 'lists' }; rerender(); }}><${Icon} n="list" /> Auswahllisten …</button>
        <button class="btn sm" onClick=${() => { app.modal = { type: 'sequences' }; rerender(); }}><${Icon} n="list" /> Prüfsequenzen …</button>
        <button class="btn sm" disabled=${!connected || busy} onClick=${saveSeq}>Sequenzen sichern</button>
        <button class="btn sm" onClick=${() => api.call('devTransfer')}><${Icon} n="folder" /> Transfer-Ordner</button></div>
      ${ports.length > 1 ? html`<label class="hstack">Schnittstelle <select class="f" value=${port} onChange=${(e) => { devState.port = e.target.value; re(); }}>
        ${ports.map((p) => html`<option value=${p.path}>${p.label} – ${p.path}</option>`)}</select></label>` : null}
      ${!ports.length ? html`<div class="muted small">Kein COM-Port gefunden. Der PROFITEST erscheint unter Windows als serielles USB-Gerät; der Treiber kommt mit Windows bzw. mit ETC.</div>` : null}
      ${i ? html`<div class="muted small">${i.manufacturer} ${i.type} (${i.orderno}) · FW ${i.firmware} · kalibriert ${i.calibdate}, nächste Kalibrierung ${i.recalibdate}</div>` : null}
    </div></details>
    <details><summary>Ablauf anzeigen</summary><div class="log" ref=${logRef} style="margin-top:8px">${devState.log.join('\n')}</div></details>
  </div></div>`;
}

// ---------------------------------------------------------------- Einstellungen
export function SettingsDialog({ close, setSetting }) {
  const [, tick] = useState(0);
  const [hasKey, setHasKey] = useState(false);
  const [keyInput, setKeyInput] = useState('');
  const [tpl, setTpl] = useState('');
  const [oll, setOll] = useState(null);
  const [etc, setEtc] = useState(null);
  const checkEtc = (reload) => api.call('etcStatus', reload).then(setEtc).catch(() => {});
  useEffect(() => {
    checkEtc(false);
    api.call('planKey', 'has').then(setHasKey).catch(() => {});
    api.call('devTemplate').then((t) => setTpl(t || '')).catch(() => {});
    api.call('planRecognize', { op: 'ollamaStatus' }).then(setOll).catch(() => {});
  }, []);
  const S = (k) => C.S(k) || '';
  const set = (k, v) => { setSetting(k, v); tick((x) => x + 1); };
  const text = (label, k, ph) => html`<label><span>${label}</span><input class="f" placeholder=${ph || ''} value=${S(k)} onInput=${(e) => set(k, e.target.value)} /></label>`;
  const file = (label, k, filters) => html`<label><span>${label}</span><span class="hstack" style="gap:6px"><input class="f grow" value=${S(k)} onInput=${(e) => set(k, e.target.value)} />
    <button class="btn sm" onClick=${async () => { const f = await api.call('pickFile', filters); if (f) set(k, f); }}>Wählen …</button></span></label>`;
  const img = [{ name: 'Bilder', extensions: ['png', 'jpg', 'jpeg', 'bmp'] }];
  return html`<div class="overlay"><div class="modal settings" style="width:620px">
    <div class="hstack"><h2 class="grow">Einstellungen</h2><button class="btn primary" onClick=${close}>Fertig</button></div>
    <div>
      <h3>Auftragnehmer (erscheint im Protokoll)</h3>
      ${text('Firma', 'an.firma')}${text('Straße', 'an.anschrift')}${text('PLZ Ort', 'an.plzort')}${text('Telefon', 'an.telefon')}
      ${file('Logo (oben links im Protokoll)', 'an.logo', img)}
      <label><span></span><span class="hstack" style="gap:6px"><input type="checkbox" checked=${!C.S('an.etcLogoAus')} onChange=${(e) => set('an.etcLogoAus', e.target.checked ? null : true)} />
        Ohne eigenes Logo das ETC-Standardlogo verwenden</span></label>
      ${file('Briefkopf (Verteiler-Prüfung)', 'vp.briefkopf', img)}
      <h3>Vorbelegung für neue Kunden</h3>
      ${text('Prüfer', 'an.pruefer')}${text('Messgerät', 'an.messgeraet')}${text('Ort (Unterschrift)', 'an.ort')}
      <h3>Prüfgerät</h3>
      <label><span>Vorlage für das Senden</span><span class="hstack" style="gap:6px"><input class="f grow" placeholder=${tpl || 'keine gefunden'} value=${S('dev.vorlage')} onInput=${(e) => set('dev.vorlage', e.target.value)} />
        <button class="btn sm" onClick=${async () => { const f = await api.call('pickFile', [{ name: 'ETC-Sendedatei', extensions: ['xml'] }]); if (f) set('dev.vorlage', f); }}>Wählen …</button></span></label>
      <div class="muted small" style="margin-left:190px">Eine von ETC gesendete Datei (Transfer\\Profitest_M\\Send\\Database\\DB_….xml). Sie liefert CONFIG und Prüfsequenzen. Leer = automatisch suchen${tpl ? ' (gefunden: ' + tpl.split(/[\\/]/).pop() + ')' : ''}.</div>
      <label><span>ETC-Transfer-Ordner</span><span class="hstack" style="gap:6px"><input class="f grow" value=${S('dev.etcTransfer')} onInput=${(e) => set('dev.etcTransfer', e.target.value)} />
        <button class="btn sm" onClick=${async () => { const f = await api.call('pickFolder'); if (f) set('dev.etcTransfer', f); }}>Wählen …</button></span></label>
      <h3>ETC-Software</h3>
      <label><span>Ordner „Electric Testing Center“</span><span class="hstack" style="gap:6px"><input class="f grow" placeholder="automatisch suchen" value=${S('etc.programm')} onInput=${(e) => set('etc.programm', e.target.value)} />
        <button class="btn sm" onClick=${async () => { const f = await api.call('pickFolder'); if (f) { set('etc.programm', f); checkEtc(true); } }}>Wählen …</button>
        <button class="btn sm" onClick=${() => checkEtc(true)}>Prüfen</button></span></label>
      <div class="muted small" style="margin-left:190px">Die ETC-Messwerttabelle und das Standardlogo werden aus einer installierten ETC-Software gelesen und nicht mit dieser App verteilt.
        ${etc ? (etc.layout ? ' Gefunden: ' + etc.quelle : ' Keine ETC-Berichtsvorlage gefunden. Ohne ETC fehlt im Protokoll die ETC-Messwerttabelle.') : ''}</div>
      <h3>Erkennung (Foto / Schaltplan)</h3>
      <label><span>Claude API-Schlüssel</span><span class="hstack" style="gap:6px">
        <input class="f grow" type="password" placeholder=${hasKey ? 'gespeichert' : 'sk-ant-…'} value=${keyInput} onInput=${(e) => setKeyInput(e.target.value)} />
        <button class="btn sm" onClick=${async () => { setHasKey(await api.call('planKey', 'save', keyInput)); setKeyInput(''); }}>${keyInput ? 'Speichern' : hasKey ? 'Löschen' : 'Speichern'}</button></span></label>
      ${text('Claude-Modell', 'plan.model', 'claude-opus-5-5')}
      ${text('Lokales Modell (Ollama)', 'plan.ollamaModel', 'qwen3-vl:8b')}
      <div class="muted small" style="margin-left:190px">Der Schlüssel wird mit der Windows-Anmeldung verschlüsselt gespeichert. Fotos werden nur beim Erkennen mit Claude an Anthropic gesendet.
        Ollama: einmalig von ollama.com installieren, dann „ollama pull ${S('plan.ollamaModel') || 'qwen3-vl:8b'}“ (ca. 6 GB). ${oll ? (oll.running ? (oll.hasModel ? 'Ollama läuft, Modell vorhanden.' : 'Ollama läuft, Modell fehlt.') : 'Ollama läuft gerade nicht.') : ''}</div>
    </div>
  </div></div>`;
}

// ---------------------------------------------------------------- Auswahllisten (SelectionLists.swift)
export function ListsDialog({ app, rerender, setSetting }) {
  const [lists, setLists] = useState(null);
  const [cur, setCur] = useState(0);
  useEffect(() => { api.call('devLists').then(setLists).catch(() => setLists([])); }, []);
  const back = () => { app.modal = { type: 'device' }; rerender(); };
  const save = (l) => { setSetting('sll.' + l.id, l.items.slice()); setLists(lists.slice()); };
  const l = lists && lists.length ? lists[Math.min(cur, lists.length - 1)] : null;
  return html`<div class="overlay"><div class="modal" style="width:720px;height:560px">
    <div class="hstack"><h2 class="grow">Auswahllisten des Prüfgeräts</h2><button class="btn primary" onClick=${back}>Fertig</button></div>
    ${lists && !lists.length ? html`<div class="muted">Noch keine Gerätedaten vorhanden. Bitte zuerst „Vom Gerät holen“.</div>` : null}
    ${l ? html`<div class="hstack grow" style="align-items:stretch;min-height:0">
      <div style="width:220px;overflow:auto;border:1px solid var(--line);border-radius:6px">
        ${lists.map((x, i) => html`<div class=${'row' + (i === cur ? ' sel' : '')} style="padding:5px 8px" onClick=${() => setCur(i)}>${x.title}</div>`)}</div>
      <div class="vstack grow" style="gap:6px;min-width:0">
        <div class="muted small">${l.fixedSlots ? `${l.maxCount} feste Plätze, max. ${l.maxChars} Zeichen` : `bis ${l.maxCount} Einträge, max. ${l.maxChars} Zeichen`}</div>
        <div class="grow" style="overflow:auto;border:1px solid var(--line);border-radius:6px;padding:4px">
          ${l.items.map((t, j) => html`<div class="hstack" style="gap:6px;padding:2px 0"><span class="muted" style="width:30px;text-align:right">${j + 1}</span>
            <input class="f grow" value=${t} maxLength=${l.maxChars} onInput=${(e) => { l.items[j] = e.target.value.slice(0, l.maxChars); save(l); }} />
            ${!l.fixedSlots ? html`<button class="ibtn" onClick=${() => { l.items.splice(j, 1); save(l); }}>−</button>` : null}</div>`)}</div>
        <div class="hstack">${!l.fixedSlots ? html`<button class="btn sm" disabled=${l.items.length >= l.maxCount} onClick=${() => { l.items.push(''); save(l); }}>Eintrag hinzufügen</button>` : null}
          <span class="spacer"></span><button class="btn sm" onClick=${async () => { setSetting('sll.' + l.id, null); setLists(await api.call('devLists')); }}>Wie im Gerät</button></div>
      </div></div>
      <div class="muted small">Änderungen werden beim nächsten „Ins Gerät schreiben“ mit übertragen.</div>` : null}
  </div></div>`;
}

export function SequencesDialog({ app, rerender }) {
  const [seqs, setSeqs] = useState(null);
  useEffect(() => { api.call('devSequenceList').then(setSeqs).catch(() => setSeqs([])); }, []);
  const back = () => { app.modal = { type: 'device' }; rerender(); };
  return html`<div class="overlay"><div class="modal" style="width:640px;height:560px">
    <div class="hstack"><h2 class="grow">Prüfsequenzen im Gerät</h2><button class="btn primary" onClick=${back}>Fertig</button></div>
    <div class="grow" style="overflow:auto">
      ${seqs && !seqs.length ? html`<div class="muted">Keine Sequenzen in den letzten Gerätedaten gefunden.</div>` : null}
      ${(seqs || []).map((s) => html`<div style="margin-bottom:10px"><b>${s.name}</b>${s.steps.map((st, i) => html`<div class="s12" style="padding-left:10px">${i + 1}. ${st}</div>`)}</div>`)}
    </div>
    <div class="muted small">Die Sequenzen bleiben beim Senden der Struktur im Gerät erhalten.</div>
  </div></div>`;
}

export function ScreenDialog({ app, rerender, pixels }) {
  const ref = useRef();
  const n = 4;
  useEffect(() => {
    const cv = ref.current; const ctx = cv.getContext('2d');
    ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, 128 * n, 128 * n); ctx.fillStyle = '#000';
    for (let y = 0; y < 128; y++) for (let x = 0; x < 128; x++) if (pixels[y][x]) ctx.fillRect(x * n, y * n, n, n);
  }, []);
  const back = () => { app.modal = { type: 'device' }; rerender(); };
  const png = () => new Promise((res) => ref.current.toBlob(async (b) => res(new Uint8Array(await b.arrayBuffer())), 'image/png'));
  return html`<div class="overlay"><div class="modal" style="width:auto">
    <canvas ref=${ref} width=${128 * n} height=${128 * n} style="border:1px solid var(--line);image-rendering:pixelated"></canvas>
    <div class="hstack"><button class="btn" onClick=${async () => api.call('saveScreen', await png())}>Als PNG sichern …</button>
      <button class="btn" onClick=${() => ref.current.toBlob((b) => navigator.clipboard.write([new ClipboardItem({ 'image/png': b })]))}>Kopieren</button>
      <span class="spacer"></span><button class="btn primary" onClick=${back}>Schließen</button></div>
  </div></div>`;
}
