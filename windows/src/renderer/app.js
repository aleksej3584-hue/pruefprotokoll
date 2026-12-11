// Prüfprotokoll – Oberfläche (Port von UI.swift, StructureEditor, MeasureTable, VerteilerPruefung, Checklists, Remarks, DeviceView)
import { render } from './vendor/preact.mjs';
import { useState, useEffect, useRef } from './vendor/hooks.mjs';
import { html, Icon, KindIcon, StatusIcon, StatusBadge, Card, Combo, Seg, ioValues, Select, Metric, Menu, kindTint } from './ui.js';
import { DeviceDialog, SettingsDialog, ListsDialog, SequencesDialog, ScreenDialog } from './dialogs.js';
import { PlanImportDialog } from './plan.js';

const C = window.Core;
const api = window.api;
const { Eval, VP, DeviceData, Catalog, Checklist, Remarks, ETC } = C;

// ---------------------------------------------------------------- Zustand
export const app = {
  store: new C.Store([]), sel: null, history: [], tab: 0, search: '', expanded: new Set(), modal: null, menu: null,
  toast: null, ports: [], dataDir: '', imageDir: '', version: '', pendingUpload: null,
};
let force = () => {};
export const rerender = () => force();
let saveTimer = null;
export function persist() {
  if (saveTimer) clearTimeout(saveTimer);
  saveTimer = setTimeout(() => { saveTimer = null; api.call('save', app.store.roots).catch((e) => toast('Speichern fehlgeschlagen: ' + e.message)); }, 250);
}
/// Änderung am Datenbestand: ausführen, speichern, neu zeichnen
export function mut(fn) { const r = fn(); persist(); rerender(); return r; }
export function toast(s) { app.toast = s; rerender(); setTimeout(() => { if (app.toast === s) { app.toast = null; rerender(); } }, 4500); }
export function setSetting(k, v) {
  if (v == null || v === '') delete C.settings[k]; else C.settings[k] = v;
  api.call('setting', k, v).catch(() => {});
}
export function alertBox(title, text) { app.modal = { type: 'alert', title, text }; rerender(); }
export function confirmBox(title, text, buttons) {
  return new Promise((resolve) => { app.modal = { type: 'confirm', title, text, buttons, resolve }; rerender(); });
}
async function run(p) { try { return await p; } catch (e) { alertBox(e.message); return null; } }

export const node = (id) => (id ? app.store.node(id) : null);
export const imgURL = (name) => 'ppimg://bilder/' + encodeURIComponent(name);
function select(id) {
  if (id === app.sel) return;
  if (app.sel) { app.history.push(app.sel); if (app.history.length > 100) app.history.shift(); }
  app.sel = id;
  const n = node(id);
  if (n) {
    for (const a of app.store.ancestors(id)) app.expanded.add(a.id);
    if (C.isContainer(n)) { if (app.tab !== 4 && app.tab !== 5) app.tab = 3; } else if (app.tab > 2) app.tab = 0;
  }
  rerender();
}
function back() {
  while (app.history.length) { const last = app.history.pop(); if (node(last)) { app.sel = last; rerender(); return; } }
  app.sel = null; rerender();
}
const customerOf = (id) => app.store.customerOf(id);
const hasItems = (n) => C.allNodes(n).some((x) => x.kind === 'stromkreis' || x.kind === 'rcd');
const statusOf = (n) => (n.kind === 'stromkreis' || n.kind === 'rcd' ? Eval.status(n) : Eval.subtreeStatus(n));
const measCount = (n) => C.allNodes(n).flatMap((x) => x.records).filter((r) => r.name === 'MEASUREMENT').length;
const titleOf = (n) => n.name || ETC.tagTitles[n.props['etc.tag'] || ''] || C.KindTitle[n.kind];

// ---------------------------------------------------------------- Aktionen (App.swift)
function addNode(kind, parent) { const id = mut(() => app.store.add(kind, parent)); if (parent) app.expanded.add(parent); select(id); }
function duplicate(id, clean) { if (!id) return; const n = mut(() => app.store.duplicate(id, clean)); if (n) select(n); }
async function askDelete(id) {
  const n = node(id); if (!n) return;
  const r = await confirmBox(`„${n.name}“ wirklich löschen?`, 'Alle darunterliegenden Einträge werden ebenfalls gelöscht.', [['Löschen', 'danger'], ['Abbrechen']]);
  if (r !== 0) return;
  const parent = app.store.ancestors(id).pop();
  mut(() => app.store.delete(id));
  app.sel = parent ? parent.id : null; rerender();
}
async function importETC() {
  const r = await run(api.call('importETC'));
  if (!r) return;
  const res = mut(() => app.store.importETC(r));
  const last = app.store.roots[app.store.roots.length - 1]; if (last) select(last.id);
  alertBox('Import erfolgreich', `${res.count} Kunde(n) aus „${r.file}“ (${res.device}) importiert.`);
}
const exportETC = (customers) => run(api.call('exportETC', customers));
const exportPDF = (c) => c && run(api.call('pdfETC', c));
const exportBarcodes = (c) => c && run(api.call('pdfBarcodes', c));
const exportCSV = (c) => c && run(api.call('csv', c));
const exportCompact = (c) => c && run(api.call('pdfCompact', c));
async function exportDB() { await run(api.call('exportDB', app.store.roots)); }
async function importDB() {
  const nodes = await run(api.call('importDB'));
  if (!nodes) return;
  mut(() => { for (const n of nodes) app.store.roots.push(C.reIdentified(n, false)); });
  toast(`${nodes.length} Einträge importiert.`);
}
function openDevice(uploadId) { app.pendingUpload = uploadId || null; app.modal = { type: 'device' }; rerender(); }

function nodeMenuItems(n) {
  const items = C.ChildKinds[n.kind].map((k) => ({ label: 'Neu: ' + C.KindTitle[k], action: () => addNode(k, n.id) }));
  if (n.kind === 'kunde') {
    items.push('-', { label: 'Prüfprotokoll als PDF …', action: () => exportPDF(n) },
      { label: 'Barcodeliste als PDF …', action: () => exportBarcodes(n) }, { label: 'Messwerte als CSV (Excel) …', action: () => exportCSV(n) });
  }
  if (hasItems(n)) {
    items.push('-', { label: 'Besichtigung/Erprobung überall i.O. setzen', action: () => mut(() => app.store.markAllInspected(n.id)) },
      { label: 'Messwerte aus Gerätedaten neu übernehmen', action: () => mut(() => app.store.refillFromDevice(n.id)) });
  }
  items.push('-', { label: 'Duplizieren', action: () => duplicate(n.id, false) },
    { label: 'Duplizieren ohne Messwerte (neue Prüfung)', action: () => duplicate(n.id, true) },
    '-', { label: 'Löschen …', danger: true, action: () => askDelete(n.id) });
  return items;
}

// ---------------------------------------------------------------- Seitenleiste
function Sidebar() {
  const roots = C.filterTree(app.store.roots, app.search);
  const searching = app.search.trim() !== '';
  const ref = useRef();
  useEffect(() => { app.focusSearch = () => ref.current && ref.current.focus(); });
  const rows = [];
  const walk = (n, depth) => {
    const open = searching || app.expanded.has(n.id);
    rows.push(html`<${SidebarRow} n=${n} depth=${depth} open=${open} />`);
    if (open) n.children.forEach((c) => walk(c, depth + 1));
  };
  roots.forEach((n) => walk(n, 0));
  const gossen = app.ports.find((p) => p.isGossen);
  return html`<aside class="side">
    <div class="search"><input ref=${ref} placeholder="Suchen" value=${app.search} onInput=${(e) => { app.search = e.target.value; rerender(); }} /></div>
    <div class="sect">Kunden</div>
    <div class="tree">${rows}
      ${!app.store.roots.length ? html`<div class="muted" style="text-align:center;padding:30px 0">Noch keine Kunden</div>` : null}</div>
    <div class="foot">
      <button class="btn plain sm" onClick=${() => addNode('kunde', null)}><${Icon} n="plus" color="var(--brand)" /> Neuer Kunde</button>
      <span class=${'dot' + (gossen ? ' on' : '')}><i></i>${gossen ? 'Prüfgerät bereit' : 'kein Prüfgerät'}</span>
    </div></aside>`;
}
function SidebarRow({ n, depth, open }) {
  const p = n.props;
  let sub = null;
  if (C.isContainer(n)) {
    const all = C.allNodes(n);
    sub = `${all.filter((x) => x.kind === 'rcd').length} FI · ${all.filter((x) => x.kind === 'stromkreis').length - (n.kind === 'stromkreis' ? 1 : 0)} Stromkreise`;
  } else if (n.kind === 'stromkreis') sub = `${p.char || ''}${p.inenn || ''} A · ${p.leitung || ''} ${p.adern || ''}×${p.querschnitt || ''}`.trim();
  else if (n.kind === 'rcd') sub = `Typ ${p.typ || ''} · ${p.idn || ''} mA`;
  else if (n.kind === 'kunde') sub = [p.ort, p.datum].filter((x) => x).join(' · ') || null;
  else if (n.kind === 'betriebsmittel') sub = p.typ || null;
  const st = n.kind === 'stromkreis' || n.kind === 'rcd' ? Eval.status(n) : hasItems(n) ? Eval.subtreeStatus(n) : null;
  const toggle = (e) => { e.stopPropagation(); if (app.expanded.has(n.id)) app.expanded.delete(n.id); else app.expanded.add(n.id); rerender(); };
  return html`<div class=${'row' + (app.sel === n.id ? ' sel' : '')} style=${{ paddingLeft: 6 + depth * 14 + 'px' }}
      onClick=${() => select(n.id)} onDblClick=${toggle}
      onContextMenu=${(e) => { e.preventDefault(); select(n.id); app.menu = { x: e.clientX, y: e.clientY, items: nodeMenuItems(n) }; rerender(); }}>
    <span class="tw" onClick=${toggle}>${n.children.length ? (open ? '▾' : '▸') : ''}</span>
    <${KindIcon} kind=${n.kind} size=${20} />
    <div class="nm"><div style=${{ fontWeight: n.kind === 'kunde' ? 600 : 400 }}>${titleOf(n)}</div>${sub ? html`<div class="sub">${sub}</div>` : null}</div>
    ${st ? html`<${StatusIcon} status=${st} size=${12} />` : null}
  </div>`;
}

// ---------------------------------------------------------------- Werkzeugleiste
function Toolbar() {
  const n = node(app.sel);
  const cust = customerOf(app.sel);
  const childKinds = n ? C.ChildKinds[n.kind] : [];
  const path = n ? app.store.ancestors(n.id).map((a) => a.name).join(' › ') : '';
  const pop = (e, items) => { const r = e.currentTarget.getBoundingClientRect(); app.menu = { x: r.left, y: r.bottom + 4, items }; rerender(); };
  return html`<div class="toolbar">
    <button class="ibtn" title="Zurück (Alt+←)" disabled=${!app.sel} onClick=${back}><${Icon} n="chevronL" /></button>
    <button class="ibtn" title="Startseite (Strg+0)" onClick=${() => { app.sel = null; rerender(); }}><${Icon} n="house" /></button>
    <div class="title"><b>${n ? n.name : 'Prüfprotokoll'}</b><span>${path}</span></div>
    <button class="btn" onClick=${(e) => pop(e, [{ label: 'Kunde', action: () => addNode('kunde', null) }].concat(childKinds.length ? ['-'] : [],
      childKinds.map((k) => ({ label: C.KindTitle[k], action: () => addNode(k, app.sel) }))))}><${Icon} n="plus" /> Neu</button>
    <button class="btn" title="Daten mit dem PROFITEST austauschen" onClick=${() => openDevice()}><${Icon} n="cable" /> Prüfgerät</button>
    <button class="btn" disabled=${!cust} title="Prüfprotokoll als PDF erstellen" onClick=${() => exportPDF(cust)}><${Icon} n="doc" /> Protokoll</button>
    <button class="btn" onClick=${(e) => pop(e, [
      { label: 'ETC-Datei importieren …', action: importETC },
      { label: 'ETC-Datei exportieren …', disabled: !cust, action: () => exportETC([cust]) }, '-',
      { label: 'Barcodeliste als PDF …', disabled: !cust, action: () => exportBarcodes(cust) },
      { label: 'Messwerte als CSV (Excel) …', disabled: !cust, action: () => exportCSV(cust) },
      { label: 'Kompaktes Protokoll als PDF …', disabled: !cust, action: () => exportCompact(cust) }, '-',
      { label: 'Duplizieren', disabled: !app.sel, action: () => duplicate(app.sel, false) },
      { label: 'Duplizieren ohne Messwerte', disabled: !app.sel, action: () => duplicate(app.sel, true) }, '-',
      { label: 'Einstellungen …', action: () => { app.modal = { type: 'settings' }; rerender(); } }, '-',
      { label: 'Löschen …', danger: true, disabled: !app.sel, action: () => askDelete(app.sel) }])}><${Icon} n="more" /> Mehr</button>
  </div>`;
}

// ---------------------------------------------------------------- Startseite
function Welcome() {
  const all = app.store.roots.flatMap(C.allNodes);
  const items = all.filter((x) => x.kind === 'stromkreis' || x.kind === 'rcd');
  const fails = items.filter((x) => Eval.status(x) === 'fail').length;
  const port = app.ports.find((p) => p.isGossen);
  const hr = new Date().getHours();
  const greeting = hr < 11 ? 'Guten Morgen' : hr < 18 ? 'Guten Tag' : 'Guten Abend';
  const customers = app.store.roots.filter((r) => r.kind === 'kunde');
  const stat = (v, l, alert) => html`<div class="stat"><b style=${alert ? { color: '#ff7373' } : {}}>${v}</b><span>${l}</span></div>`;
  return html`<div class="page">
    <div class="hero">
      <div class="hstack" style="gap:18px">
        <img src="../../resources/icon.png" width="60" height="60" style="border-radius:14px;box-shadow:0 3px 8px rgba(0,0,0,.3)" onError=${(e) => { e.target.style.display = 'none'; }} />
        <div class="grow"><div style="font-size:13px;font-weight:500;opacity:.7">${greeting}</div>
          <div style="font-size:30px;font-weight:700">Prüfprotokoll</div>
          <div style="opacity:.75">Anlagen prüfen und dokumentieren nach DIN VDE 0100-600 – mit dem PROFITEST.</div></div>
        <span class="pill"><i style=${{ width: '8px', height: '8px', borderRadius: '50%', background: port ? 'var(--green)' : 'rgba(255,255,255,.4)', display: 'inline-block' }}></i>
          ${port ? 'Prüfgerät bereit' : 'Prüfgerät nicht angeschlossen'}</span>
      </div>
      <div class="stats">${stat(customers.length, 'Kunden')}${stat(all.filter(C.isContainer).length, 'Verteiler')}
        ${stat(all.filter((x) => x.kind === 'stromkreis').length, 'Stromkreise')}${stat(all.flatMap((x) => x.records).filter((r) => r.name === 'MEASUREMENT').length, 'Messungen')}
        ${stat(fails, 'Mängel', fails > 0)}</div>
    </div>
    <div class="actions">
      ${[['Daten vom Prüfgerät holen', 'PROFITEST per USB anschließen und Messwerte übernehmen', 'cable', 'var(--green)', () => openDevice()],
        ['Neuen Kunden anlegen', 'Kunde, Verteiler und Stromkreise von Hand erfassen', 'person', 'var(--blue)', () => addNode('kunde', null)],
        ['ETC-Datei öffnen', 'Struktur oder Gerätedaten aus ETC importieren', 'down', 'var(--orange)', importETC]].map(([t, s, i, c, a]) => html`
        <button class="tile" onClick=${a}><span class="ic" style=${{ background: c }}><${Icon} n=${i} size="18" /></span>
          <b>${t}</b><span class="muted s12">${s}</span></button>`)}
    </div>
    ${customers.length ? html`<div class="vstack" style="gap:8px"><b style="font-size:15px">Kunden</b>
      ${customers.slice().reverse().map((c) => html`<button class="listbtn" onClick=${() => select(c.id)}>
        <${KindIcon} kind="kunde" size=${28} /><div class="grow"><div style="font-weight:500">${c.name}</div>
        <div class="muted small">${C.allNodes(c).filter((x) => x.kind === 'stromkreis').length} Stromkreise · ${c.props.datum || ''}</div></div>
        <${StatusBadge} status=${Eval.subtreeStatus(c)} /><${Icon} n="chevronR" color="var(--faint)" /></button>`)}</div>` : null}
  </div>`;
}

// ---------------------------------------------------------------- Feldraster
function FieldGrid({ n, fields }) {
  const cells = [];
  for (const f of fields) {
    cells.push(html`<div class="l">${f.label}</div>`);
    if (f.options.length === 2 && f.options[0] === 'i.O.' && f.options[1] === 'n.i.O.') {
      cells.push(html`<div><${Seg} value=${n.props[f.key] || ''} values=${ioValues} onChange=${(v) => mut(() => { if (v) n.props[f.key] = v; else delete n.props[f.key]; })} /></div>`);
    } else {
      cells.push(html`<${Combo} value=${n.props[f.key]} options=${f.options} unit=${f.unit} onInput=${(v) => mut(() => { n.props[f.key] = v; })} />`);
    }
  }
  return html`<div class="fgrid">${cells}</div>`;
}

// ---------------------------------------------------------------- Detailansicht
function Breadcrumb({ n }) {
  return html`<div class="crumb"><a title="Startseite" onClick=${() => { app.sel = null; rerender(); }}><${Icon} n="house" size="13" /></a>
    ${app.store.ancestors(n.id).map((a) => html`<${Icon} n="chevronR" size="10" color="var(--faint)" />
      <a onClick=${() => select(a.id)}><span style=${{ color: kindTint[a.kind] }}>●</span>${a.name}</a>`)}</div>`;
}
function NodeDetail({ n }) {
  const allFields = n.kind === 'objekt' ? C.dynamicFields(n) : C.fields(n.kind);
  const hasMeas = allFields.some((f) => f.measurement);
  const cont = C.isContainer(n);
  const tabs = [];
  if (cont) tabs.push([3, 'FI / LS / Zuleitung'], [4, 'Messwerte'], [5, 'Verteiler-Prüfung']);
  tabs.push([0, 'Angaben']);
  tabs.push([1, hasMeas ? (cont ? 'Messwerte Zuleitung' : 'Messwerte') : 'Übersicht']);
  if (n.kind === 'kunde') tabs.push([2, 'Besichtigung & Erprobung']);
  const tab = tabs.some((t) => t[0] === app.tab) ? app.tab : tabs[0][0];
  const status = statusOf(n);
  let body;
  switch (tab) {
    case 0: body = html`<${Details} n=${n} fields=${allFields.filter((f) => !f.measurement)} />`; break;
    case 3: body = html`<${StructureEditor} v=${n} />`; break;
    case 4: body = html`<${MeasureTable} v=${n} />`; break;
    case 5: body = html`<${VPView} v=${n} />`; break;
    case 2: body = html`<div class="vstack"><${ChecklistPane} n=${n} /><${RemarksPane} n=${n} /></div>`; break;
    default: body = hasMeas ? html`<${Measurements} n=${n} fields=${allFields.filter((f) => f.measurement)} />` : html`<${Overview} n=${n} />`;
  }
  const showTiles = cont || n.kind === 'kunde' || n.kind === 'gebaeude';
  const all = C.allNodes(n), st = all.filter((x) => x.kind === 'stromkreis' || x.kind === 'rcd').map(Eval.status);
  return html`<div class="page">
    <div class="head">
      <${KindIcon} kind=${n.kind} size=${44} />
      <div class="grow" style="display:flex;flex-direction:column;gap:3px;min-width:0">
        <${Breadcrumb} n=${n} />
        <div class="kindlabel">${n.kind === 'objekt' ? ETC.tagTitles[n.props['etc.tag'] || ''] || 'Objekt' : C.KindTitle[n.kind]}</div>
        <input class="name" placeholder="Bezeichnung" value=${n.name} onInput=${(e) => mut(() => { n.name = e.target.value; })} />
        <${StatusBadge} status=${status} />
      </div>
      <div class="vstack" style="align-items:flex-end;gap:8px">
        ${n.kind === 'kunde' ? html`<div class="hstack">
          <button class="btn lg" onClick=${() => openDevice(n.id)}><${Icon} n="up" /> Ins Prüfgerät schreiben</button>
          <button class="btn lg primary" onClick=${() => exportPDF(n)}><${Icon} n="doc" /> Protokoll erstellen</button></div>` : null}
        ${C.ChildKinds[n.kind].length && n.kind !== 'kunde' ? html`<div class="hstack" style="gap:6px">
          ${C.ChildKinds[n.kind].map((k) => html`<button class="btn" onClick=${() => addNode(k, n.id)}><${Icon} n="plus" /> ${C.KindTitle[k]}</button>`)}</div>` : null}
      </div>
    </div>
    ${showTiles ? html`<div class="tiles">
      <${Metric} value=${all.filter((x) => x.kind === 'rcd').length} label="FI-Schalter" icon="shield" tint="var(--purple)" />
      <${Metric} value=${all.filter((x) => x.kind === 'stromkreis').length} label="Stromkreise" icon="bolt" tint="var(--brand)" />
      <${Metric} value=${measCount(n)} label="Messungen" icon="wave" tint="var(--teal)" />
      <${Metric} value=${st.filter((s) => s === 'ok').length} label="in Ordnung" icon="check" tint="var(--green)" />
      <${Metric} value=${st.filter((s) => s === 'fail').length} label="Mängel" icon="warn" tint=${st.includes('fail') ? 'var(--red)' : 'var(--faint)'} />
    </div>` : null}
    <div class="tabs">${tabs.map(([k, t]) => html`<button class=${tab === k ? 'on' : ''} onClick=${() => { app.tab = k; rerender(); }}>${t}</button>`)}</div>
    ${n.kind === 'kunde' || n.kind === 'gebaeude' ? html`<${VerteilerCards} n=${n} />` : null}
    ${body}
  </div>`;
}

function VerteilerCards({ n }) {
  const vs = C.allNodes(n).filter((x) => C.isContainer(x) && !app.store.ancestors(x.id).some(C.isContainer));
  return html`<${Card} title="Verteiler" icon="grid" tint="var(--orange)">
    ${!vs.length ? html`<div class="muted s12">Noch kein Verteiler. Lege einen an und trage dort Zuleitung, FI- und LS-Schalter ein.</div>` : null}
    <div class="vgrid">
      ${vs.map((v) => html`<button class="vbtn" onClick=${() => { select(v.id); app.tab = 3; rerender(); }}>
        <${KindIcon} kind="verteiler" size=${34} /><div class="grow" style="min-width:0"><div style="font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${v.name}</div>
        <div class="muted small">${C.allNodes(v).filter((x) => x.kind === 'rcd').length} FI · ${C.allNodes(v).filter((x) => x.kind === 'stromkreis').length} Stromkreise</div></div>
        <${StatusIcon} status=${Eval.subtreeStatus(v)} /></button>`)}
      <button class="vbtn add" onClick=${() => { addNode('verteiler', n.id); app.tab = 3; rerender(); }}>
        <span class="kind" style="width:34px;height:34px;border-radius:8px;background:var(--brand)"><${Icon} n="plus" /></span><b>Verteiler anlegen</b></button>
    </div></${Card}>`;
}

function Details({ n, fields }) {
  if (n.kind !== 'kunde') return html`<${Card} title="Angaben" icon="pencil" tint=${kindTint[n.kind]}><${FieldGrid} n=${n} fields=${fields} /></${Card}>`;
  const groups = [
    ['Kunde', 'person', ['adresse', 'plz', 'ort', 'telefon', 'mail', 'ansprechpartner', 'auftrag']],
    ['Anlage', 'building', ['anlage', 'zaehlernr', 'zaehlerstand', 'evu', 'netz', 'spannung', 'frequenz']],
    ['Prüfung', 'checklist', ['pruefgrund', 'norm', 'pruefer', 'datum', 'beginn', 'ende', 'messgeraet', 'kalibrierung']],
    ['Protokoll', 'doc', ['protokollnr', 'protokollvorlage', 'naechste', 'zyklus', 'instandsetzung', 'protokollort', 'bemerkung']],
  ];
  const used = new Set(groups.flatMap((g) => g[2]));
  const rest = fields.filter((f) => !used.has(f.key));
  return html`<div class="vstack">
    ${groups.map(([t, i, keys]) => html`<${Card} title=${t} icon=${i} tint=${kindTint.kunde}>
      <${FieldGrid} n=${n} fields=${keys.map((k) => fields.find((f) => f.key === k)).filter(Boolean)} /></${Card}>`)}
    ${rest.length ? html`<${Card} title="Weitere Angaben" icon="more"><${FieldGrid} n=${n} fields=${rest} /></${Card}>` : null}
  </div>`;
}

function ValueTiles({ n }) {
  const p = n.props, checks = Eval.checks(n);
  const st = (l) => { const c = checks.find((x) => x.label.startsWith(l)); return c ? c.status : 'open'; };
  const items = n.kind === 'rcd'
    ? [['IΔ', p.ia, 'mA', st('Auslösestrom')], ['tA', p.ta, 'ms', st('Auslösezeit')], ['UΔN', p.ul, 'V', st('Berührungsspannung')]]
    : [['RLO', p.rlo, 'Ω', st('Schutzleiterwiderstand')], ['RISO', p.riso, 'MΩ', st('Isolationswiderstand')], ['Zs', p.zs, 'Ω', st('Abschaltbedingung')],
      ['Ik', p.ik ? p.ik : p.ikln, 'A', st('Abschaltbedingung')], ['ZL-N', p.zln, 'Ω', 'open']];
  return html`<div class="hstack">${items.map(([l, v, u, s]) => {
    const col = !v ? 'var(--muted)' : s === 'fail' ? 'var(--red)' : s === 'ok' ? 'var(--green)' : 'var(--text)';
    const bar = !v ? 'transparent' : s === 'fail' ? 'var(--red)' : s === 'ok' ? 'var(--green)' : 'var(--brand)';
    return html`<div class="valtile"><div class="muted small" style="font-weight:600">${l}</div>
      <div style=${{ color: col }}><b>${v || '–'}</b> <span class="s12 muted">${u}</span></div><div class="bar" style=${{ background: bar }}></div></div>`;
  })}</div>`;
}
function Measurements({ n, fields }) {
  const checks = Eval.checks(n);
  const hasDev = DeviceData.measurements(n).length || DeviceData.reports(n).length;
  return html`<div class="vstack">
    ${n.kind === 'stromkreis' || n.kind === 'rcd' ? html`<${ValueTiles} n=${n} />` : null}
    <${Card} title="Messwerte" icon="gauge" tint="var(--teal)"><${FieldGrid} n=${n} fields=${fields} /></${Card}>
    <${Card} title="Bewertung" icon="check" tint="var(--green)"><div>
      ${checks.map((c) => html`<div class=${'checkrow' + (c.status === 'fail' ? ' fail' : '')}><${StatusIcon} status=${c.status} />
        <span style="width:220px">${c.label}</span><span style="font-variant-numeric:tabular-nums">${c.value}</span><span class="spacer"></span><span class="muted">${c.limit}</span></div>`)}
      ${!checks.length ? html`<div class="muted s12">Noch keine Werte zum Bewerten.</div>` : null}</div></${Card}>
    ${hasDev ? html`<${Card} title="Messungen vom Prüfgerät" icon="cable"><${DeviceMeasurements} n=${n} /></${Card}>` : null}
  </div>`;
}
function Overview({ n }) {
  const all = C.allNodes(n), st = all.filter((x) => x.kind === 'stromkreis' || x.kind === 'rcd').map(Eval.status);
  const tile = (v, l, c) => html`<div class="valtile"><b style=${{ color: c }}>${v}</b><div class="muted small">${l}</div></div>`;
  const hasDev = DeviceData.measurements(n).length || DeviceData.reports(n).length;
  return html`<div class="vstack">
    <div class="hstack">${tile(all.filter((x) => x.kind === 'verteiler').length, 'Verteiler', 'var(--orange)')}
      ${tile(all.filter((x) => x.kind === 'stromkreis').length, 'Stromkreise', 'var(--teal)')}${tile(all.filter((x) => x.kind === 'rcd').length, 'RCDs', 'var(--purple)')}
      ${tile(st.filter((s) => s === 'ok').length, 'in Ordnung', 'var(--green)')}${tile(st.filter((s) => s === 'fail').length, 'Mängel', 'var(--red)')}
      ${tile(st.filter((s) => s === 'open').length, 'offen', 'var(--gray)')}</div>
    ${n.children.length ? html`<${Card} title="Enthält" icon="list"><div>
      ${n.children.map((c) => html`<button class="listbtn" style="border:none;padding:5px 6px" onClick=${() => select(c.id)}>
        <${KindIcon} kind=${c.kind} size=${22} /><span class="grow">${c.name}</span>
        ${c.kind === 'stromkreis' || c.kind === 'rcd' ? html`<${StatusIcon} status=${Eval.status(c)} />` : c.children.length ? html`<${StatusIcon} status=${Eval.subtreeStatus(c)} />` : null}
        <${Icon} n="chevronR" color="var(--faint)" /></button>`)}</div></${Card}>` : null}
    ${hasDev ? html`<${Card} title="Messungen vom Prüfgerät" icon="cable"><${DeviceMeasurements} n=${n} /></${Card}>` : null}
  </div>`;
}
function DeviceMeasurements({ n }) {
  const ms = DeviceData.measurements(n), reps = DeviceData.reports(n);
  const keep = ['ZLPE Leiter', 'ZLN-IK Leiter', 'RISO - Leiter', 'RISO - Nennspannung', 'RCD - Welle', 'RCD - Faktor IDN', 'STKR - Welle'];
  return html`<div class="ptable">
    <div class="ph"><span style="width:240px">Messung am Prüfgerät</span><span>Ergebnisse</span></div>
    ${ms.map((m) => html`<div class="pr" style="align-items:flex-start;padding:4px 0">
      <div><div class="hstack" style="gap:4px"><${StatusIcon} status=${m.passed === false ? 'fail' : m.passed === true ? 'ok' : 'open'} /><b>${m.title}</b></div>
        <div class="muted">${m.date}</div><div class="muted">${m.params.filter((x) => keep.includes(x[0])).map((x) => x[1]).join(' · ')}</div></div>
      <div>${m.results.filter((r) => !['f', 'ULN'].includes(r.variable) || m.results.length <= 2).map((r) => html`<div class="hstack">
        <span style="width:90px">${r.variable}</span><span style="font-variant-numeric:tabular-nums">${DeviceData.display(r)}</span><span class="spacer"></span><span class="muted">${DeviceData.limitText(r)}</span></div>`)}</div>
    </div>`)}
    ${reps.map((r) => html`<div class="pr"><div>${r.type} (${r.date})</div><div>${r.text}</div></div>`)}
  </div>`;
}

// ---------------------------------------------------------------- FI / LS / Zuleitung (StructureEditor.swift)
const isZul = (n) => n.name.toLowerCase().startsWith('zuleitung');
function combo(n, key, options, width) {
  return html`<${Combo} value=${n.props[key]} options=${options} width=${width} onInput=${(v) => mut(() => { n.props[key] = v; })} />`;
}
const nameField = (n, width) => html`<${Combo} value=${n.name} width=${width} onInput=${(v) => mut(() => { n.name = v; })} />`;
const delBtn = (n) => html`<button class="ibtn" title="Löschen" onClick=${() => mut(() => app.store.delete(n.id))}><${Icon} n="trash" /></button>`;
function StructureEditor({ v }) {
  const rcds = v.children.filter((c) => c.kind === 'rcd');
  const zul = v.kind === 'stromkreis' ? v : v.children.find((c) => c.kind === 'stromkreis' && isZul(c));
  const circuits = [];
  for (const c of v.children) {
    if (c.kind === 'stromkreis' && !isZul(c)) circuits.push([c, null]);
    if (c.kind === 'rcd') for (const s of c.children) if (s.kind === 'stromkreis') circuits.push([s, c]);
  }
  const nr = (x) => { const i = parseInt(x.props.nr, 10); return isNaN(i) || String(i) !== String(x.props.nr).trim() ? 9999 : i; };
  circuits.sort((a, b) => nr(a[0]) - nr(b[0]));
  const addZul = () => mut(() => {
    const z = app.store.add('stromkreis', v.id); const zn = node(z);
    zn.name = 'Zuleitung'; Object.assign(zn.props, { nr: '0', adern: '5', querschnitt: '10', char: 'gL/gG <5s', inenn: '35' });
    const i = v.children.indexOf(zn); v.children.splice(i, 1); v.children.unshift(zn);
  });
  const cust = customerOf(v.id);
  return html`<div class="vstack">
    <div class="hstack"><${Icon} n="scan" color="var(--teal)" /><span class="muted s12 grow">Foto vom Verteiler oder Schaltplan einlesen – Ergebnis wird vor der Übernahme angezeigt.</span>
      <button class="btn sm" onClick=${() => { app.modal = { type: 'plan', id: v.id }; rerender(); }}><${Icon} n="camera" /> Aus Foto / Schaltplan …</button></div>
    <${Card} title="1  Zuleitung (Einspeisung des Verteilers)" icon="down" tint="var(--blue)">
      ${zul ? html`<table class="g"><tr><th>Leitung</th><th>Adern</th><th>mm²</th><th>PE mm²</th><th>Vorsicherung</th><th>In A</th><th></th></tr>
        <tr><td>${combo(zul, 'leitung', Catalog.leitungsarten, 150)}</td><td>${combo(zul, 'adern', Catalog.adern, 70)}</td>
          <td>${combo(zul, 'querschnitt', Catalog.querschnitte, 80)}</td>
          <td><${Select} width=${150} value=${zul.props.pe || ''} options=${[['', 'wie Außenleiter']].concat(Catalog.querschnitte.map((q) => [q, q + ' mm²']))}
            onChange=${(x) => mut(() => { if (x) zul.props.pe = x; else delete zul.props.pe; })} /></td>
          <td>${combo(zul, 'char', Catalog.charakteristik, 170)}</td><td>${combo(zul, 'inenn', Catalog.nennstrom, 80)}</td><td>${delBtn(zul)}</td></tr></table>`
        : html`<div><button class="btn sm" onClick=${addZul}><${Icon} n="plus" /> Zuleitung anlegen</button></div>`}
    </${Card}>
    <${Card} title="2  FI-Schalter (RCD)" icon="shield" tint="var(--purple)">
      ${!rcds.length ? html`<div class="muted s12">Noch kein FI-Schalter. Mit „FI hinzufügen“ anlegen.</div>`
        : html`<table class="g" style="width:calc(100% + 12px)"><tr><th>Bezeichnung</th><th>Typ</th><th>IΔN mA</th><th>In A</th><th>Art</th><th>Stromkreise</th><th></th></tr>
          ${rcds.map((r) => html`<tr><td style="width:100%">${nameField(r)}</td><td>${combo(r, 'typ', Catalog.rcdTyp, 70)}</td><td>${combo(r, 'idn', Catalog.rcdIdn, 80)}</td>
            <td>${combo(r, 'inenn', Catalog.rcdIn, 70)}</td><td>${combo(r, 'art', Catalog.rcdArt, 120)}</td>
            <td class="muted">${r.children.filter((c) => c.kind === 'stromkreis').length}</td><td>${delBtn(r)}</td></tr>`)}</table>`}
      <div><button class="btn sm" onClick=${() => mut(() => app.store.add('rcd', v.id))}><${Icon} n="plus" /> FI hinzufügen</button></div>
    </${Card}>
    <${Card} title="3  Stromkreise (LS-Schalter)" icon="bolt" tint="var(--teal)">
      ${!circuits.length ? html`<div class="muted s12">Noch keine Stromkreise angelegt.</div>`
        : html`<table class="g" style="width:calc(100% + 12px)"><tr><th>Nr.</th><th>Bezeichnung</th><th>LS / Sicherung</th><th>In A</th><th>Leitung</th><th>Adern</th><th>mm²</th><th>hinter FI</th><th></th></tr>
          ${circuits.map(([c, rcd]) => html`<tr><td>${combo(c, 'nr', [], 46)}</td><td style="width:100%">${nameField(c)}</td>
            <td>${combo(c, 'char', Catalog.charakteristik, 80)}</td><td>${combo(c, 'inenn', Catalog.nennstrom, 66)}</td>
            <td>${combo(c, 'leitung', Catalog.leitungsarten, 96)}</td><td>${combo(c, 'adern', Catalog.adern, 56)}</td><td>${combo(c, 'querschnitt', Catalog.querschnitte, 64)}</td>
            <td><${Select} width=${130} value=${rcd ? rcd.id : v.id} options=${[[v.id, '—']].concat(rcds.map((r) => [r.id, r.name]))}
              onChange=${(x) => mut(() => app.store.move(c.id, x))} /></td><td>${delBtn(c)}</td></tr>`)}</table>`}
      <div class="hstack" style="gap:6px"><button class="btn sm" onClick=${() => mut(() => app.store.add('stromkreis', v.id))}><${Icon} n="plus" /> Stromkreis (LS)</button>
        <button class="btn sm" onClick=${(e) => { const r = e.currentTarget.getBoundingClientRect(); app.menu = { x: r.left, y: r.bottom + 4,
          items: [3, 6, 12, 24].map((k) => ({ label: k + ' Stromkreise', action: () => mut(() => app.store.addCircuits(k, v.id)) })) }; rerender(); }}>Mehrere auf einmal ▾</button></div>
    </${Card}>
    <${Card} title="Zum Prüfgerät" icon="cable" tint="var(--green)">
      <div class="hstack"><span class="muted s12 grow">Wenn alles eingetragen ist, wird der Verteiler mit allen RCDs und Stromkreisen ins Prüfgerät geschrieben. Vorher wird automatisch gesichert, was im Gerät ist.</span>
        <button class="btn lg primary" onClick=${() => openDevice(cust && cust.id)}><${Icon} n="up" /> Ins Prüfgerät schreiben</button></div>
    </${Card}>
  </div>`;
}

// ---------------------------------------------------------------- Messwerte-Tabelle (MeasureTable.swift)
const field = (n, key, w) => html`<${Combo} value=${n.props[key]} width=${w} onInput=${(x) => mut(() => { n.props[key] = x; })} />`;
const io = (n, key) => html`<${Seg} value=${n.props[key] || ''} values=${ioValues} onChange=${(x) => mut(() => { if (x) n.props[key] = x; else delete n.props[key]; })} />`;
const openBtn = (n) => html`<button class="ibtn" title="Details öffnen" onClick=${() => select(n.id)}><${Icon} n="chevronR" /></button>`;
function MeasureTable({ v }) {
  const rcds = C.allNodes(v).filter((x) => x.kind === 'rcd');
  const zul = v.kind === 'stromkreis' ? v : v.children.find((c) => c.kind === 'stromkreis' && isZul(c));
  const circuits = C.allNodes(v).filter((x) => x.kind === 'stromkreis' && (!zul || x.id !== zul.id));
  return html`<div class="vstack">
    ${zul ? html`<${Card} title="Zuleitung" icon="down" tint="var(--blue)">
      <table class="g"><tr><th></th><th>Besicht.</th><th>RLO Ω</th><th>RISO MΩ</th><th>Zs Ω</th><th>Ik L-PE</th><th>ZL-N Ω</th><th>Ik L-N</th><th>RE Ω</th><th>U V</th><th>Drehfeld</th><th>Erprob.</th></tr>
        <tr><td><${StatusIcon} status=${Eval.status(zul)} /></td><td>${io(zul, 'sicht')}</td><td>${field(zul, 'rlo', 60)}</td><td>${field(zul, 'riso', 64)}</td>
          <td>${field(zul, 'zs', 60)}</td><td>${field(zul, 'ik', 60)}</td><td>${field(zul, 'zln', 60)}</td><td>${field(zul, 'ikln', 60)}</td><td>${field(zul, 're', 60)}</td>
          <td>${field(zul, 'uln', 56)}</td><td><${Select} width=${84} value=${zul.props.drehfeld || ''} options=${[['', '–'], ['rechts', 'rechts'], ['links', 'links']]}
            onChange=${(x) => mut(() => { if (x) zul.props.drehfeld = x; else delete zul.props.drehfeld; })} /></td><td>${io(zul, 'erprobung')}</td></tr></table>
      ${DeviceData.measurements(zul).length ? html`<div class="muted small">${DeviceData.measurements(zul).length} Messung(en) vom Prüfgerät – Details über „›“ in der Zuleitung.</div>` : null}
    </${Card}>` : null}
    ${rcds.length ? html`<${Card} title="FI-Prüfung" icon="shield" tint="var(--purple)">
      <table class="g"><tr><th></th><th>RCD</th><th>IΔ mA</th><th>tA ms</th><th>UΔN V</th><th>Prüftaste</th><th></th></tr>
        ${rcds.map((r) => html`<tr><td><${StatusIcon} status=${Eval.status(r)} /></td><td style="min-width:120px" class="s12">${r.name}</td>
          <td>${field(r, 'ia', 70)}</td><td>${field(r, 'ta', 70)}</td><td>${field(r, 'ul', 70)}</td><td>${io(r, 'taste')}</td><td>${openBtn(r)}</td></tr>`)}</table>
    </${Card}>` : null}
    <${Card} title="Stromkreise" icon="bolt" tint="var(--teal)">
      ${!circuits.length ? html`<div class="muted s12">Noch keine Stromkreise – im Reiter „FI / LS / Zuleitung“ anlegen.</div>`
        : html`<table class="g"><tr><th></th><th>Nr.</th><th>Stromkreis</th><th>Besicht.</th><th>RLO Ω</th><th>RISO MΩ</th><th>Zs Ω</th><th>Ik L-PE</th><th>ZL-N Ω</th><th>Ik L-N</th><th>Erprob.</th><th></th></tr>
          ${circuits.map((c) => html`<tr><td><${StatusIcon} status=${Eval.status(c)} /></td><td class="muted s12">${c.props.nr || ''}</td><td class="s12" style="min-width:110px">${c.name}</td>
            <td>${io(c, 'sicht')}</td><td>${field(c, 'rlo', 64)}</td><td>${field(c, 'riso', 70)}</td><td>${field(c, 'zs', 64)}</td><td>${field(c, 'ik', 64)}</td>
            <td>${field(c, 'zln', 64)}</td><td>${field(c, 'ikln', 64)}</td><td>${io(c, 'erprobung')}</td><td>${openBtn(c)}</td></tr>`)}</table>`}
      <div class="hstack" style="gap:6px"><button class="btn sm" onClick=${() => mut(() => app.store.markAllInspected(v.id))}>Besichtigung und Erprobung überall i.O.</button>
        <button class="btn sm" onClick=${() => mut(() => app.store.refillFromDevice(v.id))}>Werte aus Gerätedaten neu übernehmen</button></div>
    </${Card}>
    <div class="muted small">Grün = Grenzwert eingehalten, Rot = Mangel, Grau = noch offen. Zahlen mit Komma oder Punkt, z. B. 0,35.</div>
  </div>`;
}

// ---------------------------------------------------------------- Verteiler-Prüfung (VerteilerPruefung.swift)
function VPView({ v }) {
  const cust = app.store.ancestors(v.id).find((a) => a.kind === 'kunde') || null;
  const layout = C.S('vp.layout') || 'modern';
  const val = (k) => VP.value(v, k, cust);
  const setv = (k, x) => mut(() => { v.props[VP.key(k)] = x; });
  const plain = (k) => v.props[VP.key(k)] || '';
  const setp = (k, x) => mut(() => { if (x) v.props[VP.key(k)] = x; else delete v.props[VP.key(k)]; });
  const lab = (s) => html`<div class="l" style="width:170px">${s}</div>`;
  const row = (t, k, o = {}) => html`<div class="hstack">${lab(t)}${o.multiline
    ? html`<textarea class="f grow" rows="3" value=${val(k)} onInput=${(e) => setv(k, e.target.value)}></textarea>`
    : html`<input class="f grow" value=${val(k)} onInput=${(e) => setv(k, e.target.value)} />`}${o.unit ? html`<span class="muted">${o.unit}</span>` : null}</div>`;
  const defs = VP.defects(v);
  return html`<div class="vstack">
    <div class="hstack"><span class="muted s12 grow">Protokoll „Verteiler Prüfung“ – alle Angaben, danach die Messungen, am Ende als PDF.</span>
      <${Seg} value=${layout} values=${[['modern', 'Modern'], ['klassisch', 'Klassisch']]} onChange=${(x) => { setSetting('vp.layout', x); rerender(); }} />
      <button class="btn primary" onClick=${async () => { const r = await run(api.call('pdfVP', v, cust, layout)); if (r && r.hinweis) alertBox(r.hinweis); }}><${Icon} n="doc" /> Als PDF erstellen</button></div>
    <${Card} title="Kopfdaten" icon="doc"><div class="vstack" style="gap:8px">
      ${row('Objekt', 'objekt', { multiline: true })}${row('UV Nr. / Verteiler Ort', 'uv')}
      <div class="hstack">${lab('')}<b class="s12">Absicherung des Verteilers</b></div>
      ${row('Ort', 'abs_ort')}${row('Leitung', 'abs_leitung')}${row('F Nr.', 'abs_fnr')}${row('Sicherung', 'abs_sicherung')}
      ${row('Prüfung am', 'datum')}${row('Prüfer', 'pruefer')}
      <div class="hstack">${lab('Prüfung nach')}<div class="vstack" style="gap:4px">
        ${[['erst', 'DIN VDE 0100-600 Erstprüfung'], ['wiederholung', 'DIN VDE 0105-100 Wiederholungsprüfung']].map(([k, t]) => html`
          <label class="hstack" style="gap:6px"><input type="radio" checked=${val('art') === k} onChange=${() => setv('art', k)} />${t}</label>`)}</div></div>
      <div class="hstack">${lab('Prüfanlass')}<${Select} width=${260} value=${val('anlass')} options=${VP.anlaesse.includes(val('anlass')) ? VP.anlaesse : [val('anlass')].concat(VP.anlaesse)} onChange=${(x) => setv('anlass', x)} /></div>
      ${row('Raum-Temperatur', 'raumtemp', { unit: '°C' })}${row('Zähler Nr.', 'zaehler_nr')}${row('Zähler Stand', 'zaehler_stand')}
    </div></${Card}>
    <${Card} title="Anlage, Auftrag und Messgeräte" icon="bolt"><div class="vstack" style="gap:8px">
      <div class="hstack">${lab('Netzform')}<${Seg} value=${val('netz')} values=${VP.netzformen.map((x) => [x, x])} onChange=${(x) => setv('netz', x)} />
        <span class="muted">Netzspannung</span><input class="f" style="width:110px" value=${val('spannung')} onInput=${(e) => setv('spannung', e.target.value)} /></div>
      ${row('Auftraggeber', 'auftraggeber')}${row('Betreiber', 'betreiber')}${row('Errichter (bei Erstprüfung)', 'errichter')}
      ${row('Messgerät (Typ / Serien-Nr.)', 'geraet')}${row('Kalibriert bis', 'kalibrierung')}${row('Weiteres Messgerät', 'geraet2')}${row('Kalibriert bis', 'kalibrierung2')}
    </div></${Card}>
    ${VP.sections.map((sec) => html`<${Card} title=${`${sec.number}. ${sec.title}`} icon="checklist"><div>
      ${sec.items.map((it) => html`<div class="vprow"><span class="t">${it.title}</span>
        <${Seg} value=${plain(it.key)} values=${ioValues.concat(it.nv ? [['n.v.', 'n.v.', 'nv']] : [])} onChange=${(x) => setp(it.key, x)} />
        ${it.unit ? html`<input class="f" style="width:90px" placeholder="Messwert" value=${plain(it.key + '.wert')} onInput=${(e) => setp(it.key + '.wert', e.target.value)} /><span class="muted">${it.unit}</span>` : null}
        <input class="f grow" placeholder="Bemerkung" value=${plain(it.key + '.bem')} onInput=${(e) => setp(it.key + '.bem', e.target.value)} /></div>`)}
      ${sec.number === 3 ? html`<div class="vprow"><span class="t">Erdungswiderstand</span>
          <input class="f" style="width:100px" value=${val('erdung')} onInput=${(e) => setv('erdung', e.target.value)} />
          <${Seg} value=${val('erdung_einheit')} values=${[['mΩ', 'mΩ'], ['Ω', 'Ω']]} onChange=${(x) => setv('erdung_einheit', x)} /></div>
        <div class="vprow"><span class="t">Strombelastung Zuleitung</span>
          ${['L1', 'L2', 'L3', 'N', 'PE'].map((l) => html`<span class="muted">${l}</span><input class="f" style="width:60px" value=${plain('strom_' + l)} onInput=${(e) => setp('strom_' + l, e.target.value)} /><span class="muted">A</span>`)}</div>` : null}
    </div></${Card}>`)}
    <${Card} title="Mängelliste" icon="warn" tint="var(--orange)">
      ${!defs.length ? html`<div class="muted s12">Keine Mängel: Hier erscheinen automatisch alle Prüfpunkte mit n.i.O. und alle Stromkreise mit „Bestanden: Nein“.</div>` : null}
      ${defs.map((d, i) => html`<div class="hstack" style="align-items:flex-start;padding:4px 0;border-top:${i ? '1px solid var(--line2)' : 'none'}">
        <b style="width:24px;text-align:right">${i + 1}.</b><div class="vstack grow" style="gap:4px">
          <div class="hstack" style="gap:8px"><b class="s12">${d.title}</b>${d.detail ? html`<span class="muted small">${d.detail}</span>` : null}
            ${d.refs ? html`<span class="small" style="color:var(--brand)">Bild ${d.refs}</span>` : null}</div>
          <div class="hstack"><span title="H = Hinweis, M = Mangel, W = wesentlicher Mangel"><${Seg} value=${VP.stufe(v, d)} values=${[['H', 'H'], ['M', 'M'], ['W', 'W']]}
            onChange=${(x) => mut(() => { v.props[VP.key(d.id + '.stufe')] = x; })} /></span>
            <input class="f grow" placeholder=${d.defaultMeasure} value=${plain(d.id + '.massnahme')} onInput=${(e) => setp(d.id + '.massnahme', e.target.value)} /></div></div></div>`)}
    </${Card}>
    <${Card} title="Nächste Prüfung" icon="calendar">
      <div class="hstack"><span class="muted s12">Empfohlene Frist</span>
        <${Select} width=${140} value=${val('frist')} options=${(VP.fristen.includes(val('frist')) ? VP.fristen : [val('frist')].concat(VP.fristen)).map((f) => [f, f + ' Monate'])} onChange=${(x) => setv('frist', x)} />
        <span class="muted s12">Nächste Prüfung</span><input class="f" style="width:110px" placeholder="MM/JJJJ" value=${val('naechste')} onInput=${(e) => setv('naechste', e.target.value)} /></div>
      <div class="muted small">Ortsfeste Anlagen üblich 4 Jahre (DGUV V3), in Küchen/feuchten Räumen und bei Mängeln kürzer.</div>
    </${Card}>
    <${Card} title="Bemerkungen und Ergebnis" icon="bubble">
      <textarea class="f" rows="4" placeholder="Bemerkungen" value=${plain('bemerkungen')} onInput=${(e) => setp('bemerkungen', e.target.value)}></textarea>
      <div class="hstack"><span class="s12">Ergebnis der geprüften Anlage</span>
        <${Seg} value=${VP.result(v)} values=${[['io', 'in Ordnung', 'ok'], ['nio', 'nicht in Ordnung', 'bad']]} onChange=${(x) => mut(() => { v.props[VP.key('ergebnis')] = x; })} />
        <span class="muted small">(vorgeschlagen aus den Prüfpunkten)</span></div>
    </${Card}>
    <${Card} title="Bilder" icon="photo"><${VPPhotos} v=${v} /></${Card}>
  </div>`;
}

function VPPhotos({ v }) {
  const [over, setOver] = useState(false);
  const [busy, setBusy] = useState(0);
  const list = VP.photos(v);
  const change = (f) => mut(() => { const r = VP.photos(v); f(r); const enc = Remarks.encode(r); if (enc) v.props[VP.key('bilder')] = enc; else delete v.props[VP.key('bilder')]; });
  const add = (names) => { if (names && names.length) change((r) => names.forEach((nm) => r.push({ id: C.uuid(), title: '', text: '', image: nm }))); };
  const onDrop = async (e) => {
    e.preventDefault(); setOver(false);
    const files = [...e.dataTransfer.files];
    if (!files.length) return;
    setBusy(files.length);
    try {
      const paths = files.map((f) => api.filePath(f)).filter(Boolean);
      if (paths.length) add(await api.call('addImageFiles', paths));
      else for (const f of files) add([await api.call('addImageData', new Uint8Array(await f.arrayBuffer()), (f.name.split('.').pop() || 'jpg'))]);
    } catch (err) { alertBox(err.message); }
    setBusy(0);
  };
  const bad = VP.items.filter((it) => v.props[VP.key(it.key)] === 'n.i.O.');
  return html`<div class="vstack">
    ${list.map((r, i) => html`<div class="photo">
      <div class="img" style=${{ backgroundImage: r.image ? `url("${imgURL(r.image)}")` : 'none' }}><span>B${i + 1}</span></div>
      <div class="vstack grow" style="gap:6px">
        <select class="f" style="max-width:360px" value=${r.title} onChange=${(e) => change((x) => { x[i].title = e.target.value; })}>
          <option value="">Verteiler allgemein</option>
          ${bad.length ? html`<optgroup label="Mängel (n.i.O.)">${bad.map((it) => html`<option value=${it.key}>⚠ ${it.title}</option>`)}</optgroup>` : null}
          ${VP.sections.map((sec) => html`<optgroup label=${`${sec.number}. ${sec.title}`}>
            ${sec.items.filter((it) => v.props[VP.key(it.key)] !== 'n.i.O.').map((it) => html`<option value=${it.key}>${it.title}</option>`)}</optgroup>`)}
        </select>
        <input class="f" placeholder="Beschreibung, z. B. Abdeckung gebrochen" value=${r.text} onInput=${(e) => change((x) => { x[i].text = e.target.value; })} />
      </div>
      <button class="ibtn" onClick=${() => change((x) => x.splice(i, 1))}><${Icon} n="trash" /></button></div>`)}
    <div class=${'drop' + (over ? ' on' : '')} onDragOver=${(e) => { e.preventDefault(); setOver(true); }} onDragLeave=${() => setOver(false)} onDrop=${onDrop}>
      <${Icon} n="photo" size="26" color="var(--brand)" />
      <b>${busy ? 'Fotos werden übernommen …' : 'Fotos hierher ziehen'}</b>
      <button class="btn sm" onClick=${async () => add(await run(api.call('pickImages', true)))}><${Icon} n="folder" /> Aus Dateien …</button>
      <span class="muted small">Fotos vom Handy: per Kabel, Cloud-Ordner oder „Smartphone-Link“ auf den PC holen und hierher ziehen.</span>
    </div></div>`;
}

// ---------------------------------------------------------------- Besichtigung & Erprobung, Bemerkungen
function ChecklistPane({ n }) {
  const setAll = (list, x) => mut(() => { for (const it of Checklist.items[list]) { const k = Checklist.key(list, it); if (x) n.props[k] = x; else delete n.props[k]; } });
  return html`<div class="vstack">
    ${Checklist.lists.map((list) => html`<div class="ptable" style="background:#fff">
      <div class="ph"><span class="grow">${Checklist.title[list]}</span>
        <button class="btn sm" onClick=${() => setAll(list, Checklist.choices(list)[0])}>${list === 'protokollierung' ? 'Alle ja' : 'Alle i.O.'}</button>
        <button class="btn sm" onClick=${() => setAll(list, '')}>Zurücksetzen</button></div>
      ${Checklist.items[list].map((it) => { const k = Checklist.key(list, it); return html`<div class="pr"><span>${it}</span><span>
        <${Seg} value=${n.props[k] || ''} values=${[['', '—']].concat(Checklist.choices(list).map((c) => [c, c, c === 'i.O.' || c === 'ja' ? 'ok' : c === 'entfällt' ? 'nv' : 'bad']))}
          onChange=${(x) => mut(() => { if (x) n.props[k] = x; else delete n.props[k]; })} /></span></div>`; })}
    </div>`)}
    <div><button class="btn sm" onClick=${() => mut(() => app.store.markAllInspected(n.id))}>Besichtigung und Erprobung aller Stromkreise und RCDs dieses Kunden auf i.O. setzen</button></div>
  </div>`;
}
function RemarksPane({ n }) {
  const items = Remarks.list(n);
  const change = (f) => mut(() => { const r = Remarks.list(n); f(r); const enc = Remarks.encode(r); if (enc) n.props.bemerkungen = enc; else delete n.props.bemerkungen; });
  return html`<div class="ptable" style="background:#fff">
    <div class="ph"><span class="grow">Bemerkungen (mit Bild)</span>
      <button class="btn sm" onClick=${() => change((r) => r.push({ id: C.uuid(), title: 'Bemerkung ' + (r.length + 1), text: '', image: '' }))}>Neue Bemerkung</button></div>
    ${items.map((r, i) => html`<div class="hstack" style="align-items:flex-start;padding:8px;border-bottom:1px solid var(--line2)">
      <div class="vstack grow" style="gap:4px">
        <input class="f" placeholder="Überschrift" value=${r.title} onInput=${(e) => change((x) => { x[i].title = e.target.value; })} />
        <textarea class="f" rows="2" placeholder="Text" value=${r.text} onInput=${(e) => change((x) => { x[i].text = e.target.value; })}></textarea>
        <div class="hstack" style="gap:6px">
          <button class="btn sm" onClick=${async () => { const nm = await run(api.call('pickImages', false)); if (nm && nm[0]) change((x) => { x[i].image = nm[0]; }); }}>Bild wählen …</button>
          ${r.image ? html`<button class="btn sm" onClick=${() => change((x) => { x[i].image = ''; })}>Bild entfernen</button>` : null}
          <span class="spacer"></span><button class="ibtn" onClick=${() => change((x) => x.splice(i, 1))}><${Icon} n="trash" /></button></div>
      </div>
      ${r.image ? html`<img src=${imgURL(r.image)} style="width:120px;height:90px;object-fit:contain" />` : null}</div>`)}
    ${!items.length ? html`<div class="muted" style="padding:8px">Keine Bemerkungen</div>` : null}
  </div>`;
}

// ---------------------------------------------------------------- Rahmen
function Modals() {
  const m = app.modal; if (!m) return null;
  const close = () => { app.modal = null; rerender(); };
  if (m.type === 'alert') return html`<div class="overlay" onMouseDown=${close}><div class="modal" style="width:440px" onMouseDown=${(e) => e.stopPropagation()}>
    <h2>${m.title}</h2>${m.text ? html`<div style="white-space:pre-wrap">${m.text}</div>` : null}
    <div class="hstack"><span class="spacer"></span><button class="btn primary" autofocus onClick=${close}>OK</button></div></div></div>`;
  if (m.type === 'confirm') {
    const done = (i) => { app.modal = null; rerender(); m.resolve(i); };
    return html`<div class="overlay"><div class="modal" style="width:520px">
      <h2>${m.title}</h2>${m.text ? html`<div style="white-space:pre-wrap">${m.text}</div>` : null}
      <div class="hstack"><span class="spacer"></span>${m.buttons.map(([t, k], i) => html`<button class=${'btn ' + (k === 'danger' ? 'danger' : i === 0 ? 'primary' : '')} onClick=${() => done(i)}>${t}</button>`)}</div>
    </div></div>`;
  }
  const props = { close, app, rerender, mut, toast, alertBox, confirmBox, setSetting, customerOf, select };
  if (m.type === 'device') return html`<${DeviceDialog} ...${props} />`;
  if (m.type === 'settings') return html`<${SettingsDialog} ...${props} />`;
  if (m.type === 'lists') return html`<${ListsDialog} ...${props} />`;
  if (m.type === 'sequences') return html`<${SequencesDialog} ...${props} />`;
  if (m.type === 'screen') return html`<${ScreenDialog} ...${props} pixels=${m.pixels} />`;
  if (m.type === 'plan') return html`<${PlanImportDialog} ...${props} id=${m.id} />`;
  return null;
}

function App() {
  const [, set] = useState(0);
  force = () => set((x) => x + 1);
  const n = node(app.sel);
  return html`<div class="shell">
    <${Sidebar} />
    <main class="main"><${Toolbar} /><div class="content">${n ? html`<${NodeDetail} n=${n} key=${n.id} />` : html`<${Welcome} />`}</div></main>
    <${Modals} />
    ${app.menu ? html`<${Menu} ...${app.menu} close=${() => { app.menu = null; rerender(); }} />` : null}
    ${app.toast ? html`<div class="toast">${app.toast}</div>` : null}
  </div>`;
}

// ---------------------------------------------------------------- Start
async function pollPorts() {
  try { const p = await api.call('devPorts'); const a = JSON.stringify(p), b = JSON.stringify(app.ports); if (a !== b) { app.ports = p; rerender(); } } catch (e) { /* egal */ }
}
api.on('menu', (cmd) => {
  const cust = customerOf(app.sel);
  const acts = {
    newCustomer: () => addNode('kunde', null), importETC, exportETC: () => cust && exportETC([cust]),
    exportETCAll: () => exportETC(app.store.roots.filter((r) => r.kind === 'kunde')), exportDB, importDB,
    settings: () => { app.modal = { type: 'settings' }; rerender(); }, duplicate: () => duplicate(app.sel, false), duplicateClean: () => duplicate(app.sel, true),
    delete: () => app.sel && askDelete(app.sel), back, up: () => { const a = app.sel && app.store.ancestors(app.sel).pop(); app.sel = a ? a.id : null; rerender(); },
    home: () => { app.sel = null; rerender(); }, search: () => app.focusSearch && app.focusSearch(), device: () => openDevice(),
    pdf: () => exportPDF(cust), barcodes: () => exportBarcodes(cust), csv: () => exportCSV(cust), compact: () => exportCompact(cust),
  };
  if (acts[cmd]) acts[cmd]();
});
document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && !app.modal && !app.menu && app.sel && document.activeElement === document.body) {
    const a = app.store.ancestors(app.sel).pop(); app.sel = a ? a.id : null; rerender();
  }
});
document.addEventListener('dragover', (e) => e.preventDefault());
document.addEventListener('drop', (e) => e.preventDefault());

(async () => {
  const init = await api.call('init');
  Object.assign(C.settings, init.settings || {});
  app.store = new C.Store(init.roots);
  app.dataDir = init.dataDir; app.imageDir = init.imageDir; app.version = init.version;
  render(html`<${App} />`, document.getElementById('app'));
  pollPorts(); setInterval(pollPorts, 4000);
})();
// für automatische Tests
window.__pp = { app, select, rerender, back };
