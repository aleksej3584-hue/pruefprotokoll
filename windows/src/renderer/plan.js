// Verteiler aus Foto oder Schaltplan (PlanImportView.swift): Datei wählen → erkennen → Vorschlag prüfen → übernehmen
import { useState } from './vendor/hooks.mjs';
import { html, Icon, Card, Combo, Select } from './ui.js';

const C = window.Core;
const api = window.api;
const { Catalog } = C;
const st = { file: null, preview: null, hint: '', proposal: null, mode: 'add' };

/// Store.apply(_:to:mode:) aus PlanImport.swift
function apply(store, p, vid, mode) {
  const v = store.node(vid); if (!v) return;
  const isZul = (n) => n.kind === 'stromkreis' && n.name.toLowerCase().startsWith('zuleitung');
  if (mode === 'replace') for (const c of v.children.slice()) if ((c.kind === 'rcd' || c.kind === 'stromkreis') && !isZul(c)) store.delete(c.id);
  const set = (id, vals) => { const n = store.node(id); for (const k in vals) if (String(vals[k] || '').trim()) n.props[k] = vals[k]; };
  if (p.zuleitung.vorhanden) {
    let z = v.children.find(isZul);
    if (!z) {
      const id = store.add('stromkreis', vid); z = store.node(id); z.name = 'Zuleitung'; z.props.nr = '0';
      v.children.splice(v.children.indexOf(z), 1); v.children.unshift(z);
    }
    const q = p.zuleitung; set(z.id, { leitung: q.leitung, adern: q.adern, querschnitt: q.querschnitt, pe: q.pe, char: q.char, inenn: q.inenn });
  }
  const rcdIDs = {};
  p.rcds.forEach((r, i) => {
    if (!r.uebernehmen) return;
    const id = store.add('rcd', vid);
    if (r.bezeichnung) store.node(id).name = r.bezeichnung;
    set(id, { typ: r.typ, idn: r.idn, inenn: r.inenn, art: r.art, pole: r.pole });
    rcdIDs[i] = id;
  });
  for (const c of p.stromkreise) {
    if (!c.uebernehmen) continue;
    const id = store.add('stromkreis', rcdIDs[c.fi] || vid);
    if (c.bezeichnung) store.node(id).name = c.bezeichnung;
    set(id, { nr: c.nr, char: c.char, inenn: c.inenn, leitung: c.leitung, adern: c.adern, querschnitt: c.querschnitt });
  }
}

export function PlanImportDialog({ close, app, mut, id, setSetting }) {
  const [, tick] = useState(0);
  const re = () => tick((x) => x + 1);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState(null);
  const [over, setOver] = useState(false);
  const engine = C.S('plan.engine2') === 'ollama' ? 'ollama' : 'claude';
  const p = st.proposal;
  async function load(file) {
    setErr(null); st.file = file; st.proposal = null; st.preview = null; re();
    if (/\.pdf$/i.test(file)) { st.preview = 'pdf'; re(); return; }
    try { st.preview = await api.call('planRecognize', { op: 'preview', file }); if (!st.preview) setErr('Datei kann nicht gelesen werden.'); } catch (e) { setErr(e.message); }
    re();
  }
  async function recognize() {
    setBusy(true); setErr(null);
    try { st.proposal = await api.call('planRecognize', { engine, file: st.file, extra: st.hint }); } catch (e) { setErr(e.message); }
    setBusy(false); re();
  }
  const cancel = () => { st.proposal = null; st.file = null; st.preview = null; close(); };
  const head = (s) => html`<th>${s}</th>`;
  const flag = (u) => (u ? html`<span title="unsicher erkannt – bitte prüfen" style="color:#e0a800;font-weight:700">?</span>` : null);
  const cb = (o, k) => html`<${Combo} value=${o[k]} options=${{ leitung: Catalog.leitungsarten, adern: Catalog.adern, querschnitt: Catalog.querschnitte, pe: Catalog.querschnitte,
    char: Catalog.charakteristik, inenn: Catalog.nennstrom, typ: Catalog.rcdTyp, idn: Catalog.rcdIdn, art: Catalog.rcdArt }[k] || []} onInput=${(x) => { o[k] = x; re(); }} />`;
  const setAll = (f) => { for (const c of p.stromkreise) if (!c.leitung && !c.querschnitt) f(c); re(); };
  return html`<div class="overlay"><div class="modal" style="width:1100px;height:88vh">
    <div class="hstack"><${Icon} n="scan" /><h2 class="grow">Verteiler aus Foto oder Schaltplan</h2><button class="btn" onClick=${cancel}>Abbrechen</button></div>
    <div class="hstack grow" style="align-items:stretch;min-height:0;gap:16px">
      <div class="vstack" style="width:320px;flex:none">
        <div class=${'drop' + (over ? ' on' : '')} style="min-height:200px" onDragOver=${(e) => { e.preventDefault(); setOver(true); }} onDragLeave=${() => setOver(false)}
          onDrop=${(e) => { e.preventDefault(); setOver(false); const f = e.dataTransfer.files[0]; const pth = f && api.filePath(f); if (pth) load(pth); }}>
          ${st.preview && st.preview !== 'pdf' ? html`<img src=${st.preview} style="max-width:100%;max-height:260px" />`
            : st.preview === 'pdf' ? html`<div><${Icon} n="doc" size="40" color="var(--brand)" /><div class="s12">${st.file.split(/[\\/]/).pop()}</div></div>`
            : html`<${Icon} n="photo" size="30" color="var(--brand)" /><div>Foto vom Verteiler oder Schaltplan (Bild/PDF) hierher ziehen</div>`}
          <button class="btn sm" onClick=${async () => { const f = await api.call('pickFile', [{ name: 'Bild oder PDF', extensions: ['jpg', 'jpeg', 'png', 'pdf', 'bmp', 'webp'] }]); if (f) load(f); }}>Datei wählen …</button>
        </div>
        <label class="vstack" style="gap:4px"><span class="muted small">Erkennung</span>
          <${Select} value=${engine} options=${[['claude', 'Claude (Internet, sehr genau)'], ['ollama', 'Lokales KI-Modell (Ollama)']]} onChange=${(x) => { setSetting('plan.engine2', x); re(); }} /></label>
        <div class="muted small">${engine === 'claude' ? 'Liest Fotos und PDF-Schaltpläne inkl. FI-Symbolen. Benötigt einen API-Schlüssel (Einstellungen › Erkennung).'
          : 'Liest das Foto auf diesem PC, ohne Internet und ohne Kosten. Einrichtung: Einstellungen › Erkennung.'}</div>
        <textarea class="f" rows="3" placeholder="Hinweis (optional), z. B. „obere Reihe UV Küche“" value=${st.hint} onInput=${(e) => { st.hint = e.target.value; }}></textarea>
        <button class="btn lg primary" disabled=${!st.file || busy} onClick=${recognize}>${busy ? 'Wird erkannt …' : 'Erkennen'}</button>
        ${err ? html`<div class="s12" style="color:var(--red);user-select:text">${err}</div>` : null}
      </div>
      <div class="grow" style="overflow:auto;min-width:0">
        ${!p ? html`<div class="muted" style="text-align:center;padding-top:120px">Hier erscheint der Vorschlag zum Prüfen.<br/>Erst nach „Übernehmen“ wird etwas in den Verteiler geschrieben.</div>` : html`<div class="vstack">
          ${p.hinweise.map((h) => html`<div class="s12" style="color:var(--orange)">⚠ ${h}</div>`)}
          <${Card} title="1  Zuleitung" icon="down" tint="var(--blue)">
            <label class="hstack" style="gap:6px"><input type="checkbox" checked=${p.zuleitung.vorhanden} onChange=${(e) => { p.zuleitung.vorhanden = e.target.checked; re(); }} /> Zuleitung übernehmen</label>
            ${p.zuleitung.vorhanden ? html`<table class="g"><tr>${['Leitung', 'Adern', 'mm²', 'PE mm²', 'Vorsicherung', 'In A'].map(head)}</tr>
              <tr>${['leitung', 'adern', 'querschnitt', 'pe', 'char', 'inenn'].map((k) => html`<td>${cb(p.zuleitung, k)}</td>`)}</tr></table>` : null}
          </${Card}>
          <${Card} title=${`2  FI-Schalter (${p.rcds.length})`} icon="shield" tint="var(--purple)">
            <table class="g"><tr>${['', 'Bezeichnung', 'Typ', 'IΔN mA', 'In A', 'Art', ''].map(head)}</tr>
              ${p.rcds.map((r) => html`<tr style=${{ opacity: r.uebernehmen ? 1 : 0.45 }}><td><input type="checkbox" checked=${r.uebernehmen} onChange=${(e) => { r.uebernehmen = e.target.checked; re(); }} /></td>
                <td>${cb(r, 'bezeichnung')}</td><td>${cb(r, 'typ')}</td><td>${cb(r, 'idn')}</td><td>${cb(r, 'inenn')}</td><td>${cb(r, 'art')}</td><td>${flag(r.unsicher)}</td></tr>`)}</table>
            <div><button class="btn sm" onClick=${() => { p.rcds.push({ bezeichnung: '', typ: 'A', idn: '30', inenn: '40', art: 'RCD', pole: '4', unsicher: false, uebernehmen: true }); re(); }}><${Icon} n="plus" /> FI hinzufügen</button></div>
          </${Card}>
          <${Card} title=${`3  Stromkreise (${p.stromkreise.length})`} icon="bolt" tint="var(--teal)">
            <table class="g"><tr>${['', 'Nr.', 'Bezeichnung', 'LS', 'In A', 'Leitung', 'Adern', 'mm²', 'hinter FI', ''].map(head)}</tr>
              ${p.stromkreise.map((c) => html`<tr style=${{ opacity: c.uebernehmen ? 1 : 0.45 }}><td><input type="checkbox" checked=${c.uebernehmen} onChange=${(e) => { c.uebernehmen = e.target.checked; re(); }} /></td>
                ${['nr', 'bezeichnung', 'char', 'inenn', 'leitung', 'adern', 'querschnitt'].map((k) => html`<td>${cb(c, k)}</td>`)}
                <td><${Select} width=${110} value=${String(c.fi)} options=${[['-1', '—']].concat(p.rcds.map((r, i) => [String(i), r.bezeichnung || 'FI ' + (i + 1)]))} onChange=${(x) => { c.fi = parseInt(x, 10); re(); }} /></td>
                <td>${flag(c.unsicher)}</td></tr>`)}</table>
            <div class="hstack wrap" style="gap:6px">
              <button class="btn sm" onClick=${() => { p.stromkreise.push({ nr: String(p.stromkreise.length + 1), bezeichnung: '', char: 'B/L', inenn: '16', leitung: '', adern: '', querschnitt: '', fi: -1, unsicher: false, uebernehmen: true }); re(); }}><${Icon} n="plus" /> Stromkreis hinzufügen</button>
              <button class="btn sm" onClick=${() => setAll((c) => Object.assign(c, { leitung: 'NYM-J', adern: '3', querschnitt: '1,5' }))}>Für alle: NYM-J 3×1,5</button>
              <button class="btn sm" onClick=${() => setAll((c) => Object.assign(c, { leitung: 'NYM-J', adern: '3', querschnitt: '2,5' }))}>NYM-J 3×2,5</button>
              <button class="btn sm" onClick=${() => setAll((c) => Object.assign(c, { leitung: 'NYM-J', adern: '5', querschnitt: '2,5' }))}>NYM-J 5×2,5</button>
              <button class="btn sm" onClick=${() => { p.stromkreise.forEach((c, i) => { c.nr = String(i + 1); }); re(); }}>Nummern neu vergeben</button>
              <span class="muted small">„Für alle“ füllt nur leere Leitungsfelder.</span></div>
          </${Card}></div>`}
      </div>
    </div>
    <div class="hstack">
      <${Select} width=${320} value=${st.mode} options=${[['add', 'Ergänzen'], ['replace', 'Vorhandene FI und Stromkreise ersetzen']]} onChange=${(x) => { st.mode = x; re(); }} />
      <span class="muted small grow">Gelb markierte Werte (?) sind unsicher erkannt.</span>
      <button class="btn primary" disabled=${!p || (!p.zuleitung.vorhanden && !p.rcds.length && !p.stromkreise.length)}
        onClick=${() => { mut(() => apply(app.store, p, id, st.mode)); cancel(); }}>Übernehmen</button>
    </div>
  </div></div>`;
}
