// Bausteine der Oberfläche (entsprechen UI.swift: KindIcon, StatusIcon, Card, ComboField, FieldGrid …)
import { h } from './vendor/preact.mjs';
import htm from './vendor/htm.mjs';
export const html = htm.bind(h);
const C = window.Core;

// ---------------------------------------------------------------- Symbole (einfache Strichgrafiken)
const P = {
  house: 'M3 11l9-8 9 8M5 10v10h5v-6h4v6h5V10',
  plus: 'M12 5v14M5 12h14',
  chevronL: 'M15 18l-6-6 6-6', chevronR: 'M9 6l6 6-6 6', chevronD: 'M6 9l6 6 6-6',
  bolt: 'M13 2L4 14h7l-1 8 9-12h-7z',
  shield: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z M12 8l-2 4h4l-2 4',
  grid: 'M4 4h4v4H4zM10 4h4v4h-4zM16 4h4v4h-4zM4 10h4v4H4zM10 10h4v4h-4zM16 10h4v4h-4zM4 16h4v4H4zM10 16h4v4h-4zM16 16h4v4h-4z',
  person: 'M12 12a4 4 0 100-8 4 4 0 000 8zM4 21c0-4 4-6 8-6s8 2 8 6',
  building: 'M4 21V5l8-3v19M12 8h8v13M7 8h2M7 12h2M7 16h2M15 12h2M15 16h2M2 21h20',
  plug: 'M9 2v6M15 2v6M6 8h12v4a6 6 0 01-12 0zM12 18v4',
  box: 'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10',
  cable: 'M7 3v5M17 3v5M5 8h14v3a7 7 0 01-14 0zM12 18v3',
  doc: 'M6 2h9l5 5v15H6zM14 2v6h6M9 13h8M9 17h6',
  gauge: 'M12 14l4-4M4 18a9 9 0 1116 0',
  check: 'M5 12l5 5 9-10',
  checklist: 'M9 6h11M9 12h11M9 18h11M4 6l1 1 2-2M4 12l1 1 2-2M4 18l1 1 2-2',
  warn: 'M12 3l10 18H2zM12 10v5M12 18v.5',
  trash: 'M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6',
  down: 'M12 4v12M6 11l6 6 6-6M5 20h14',
  up: 'M12 20V8M6 13l6-6 6 6M5 4h14',
  folder: 'M3 6h6l2 2h10v11H3z',
  photo: 'M3 5h18v14H3zM3 16l5-5 4 4 3-3 6 6M15 9.5a1.5 1.5 0 100-.1',
  camera: 'M4 7h4l2-3h4l2 3h4v12H4zM12 17a4 4 0 100-8 4 4 0 000 8z',
  pencil: 'M4 20h4L19 9l-4-4L4 16zM14 6l4 4',
  more: 'M5 12h.01M12 12h.01M19 12h.01',
  refresh: 'M20 11a8 8 0 10-2.3 5.7M20 4v7h-7',
  info: 'M12 22a10 10 0 100-20 10 10 0 000 20zM12 11v6M12 7.5v.5',
  clock: 'M12 22a10 10 0 100-20 10 10 0 000 20zM12 6v6l4 2',
  display: 'M3 4h18v12H3zM8 20h8M12 16v4',
  list: 'M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01',
  calendar: 'M4 5h16v16H4zM4 10h16M8 3v4M16 3v4',
  bubble: 'M4 4h16v12H8l-4 4z',
  wave: 'M2 12h4l3-8 4 16 3-8h6',
  search: 'M11 18a7 7 0 100-14 7 7 0 000 14zM21 21l-5-5',
  gear: 'M12 15a3 3 0 100-6 3 3 0 000 6zM19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 11-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 110-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 114 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 110 4h-.1a1.7 1.7 0 00-1.5 1z',
  scan: 'M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M7 12h10',
};
export const Icon = ({ n, size, color, style }) => html`<svg class="icon" viewBox="0 0 24 24" fill="none" stroke=${color || 'currentColor'}
  stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style=${Object.assign(size ? { width: size + 'px', height: size + 'px' } : {}, style || {})}><path d=${P[n] || P.box} /></svg>`;

export const kindTint = { kunde: 'var(--blue)', gebaeude: 'var(--indigo)', verteiler: 'var(--orange)', rcd: 'var(--purple)', stromkreis: 'var(--teal)', betriebsmittel: 'var(--brown)', objekt: 'var(--gray)' };
const kindIcon = { kunde: 'person', gebaeude: 'building', verteiler: 'grid', rcd: 'shield', stromkreis: 'bolt', betriebsmittel: 'plug', objekt: 'box' };
export const KindIcon = ({ kind, size = 22 }) => html`<span class="kind" style=${{ width: size + 'px', height: size + 'px', borderRadius: size * 0.24 + 'px', background: kindTint[kind] }}>
  <${Icon} n=${kindIcon[kind]} /></span>`;

export const statusColor = { ok: 'var(--green)', fail: 'var(--red)', open: 'var(--faint)' };
export const StatusIcon = ({ status, size = 14 }) => {
  if (status === 'ok') return html`<svg class="st" style=${{ width: size, height: size }} viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="var(--green)"/><path d="M7 12.5l3.2 3.2L17 9" stroke="#fff" stroke-width="2.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  if (status === 'fail') return html`<svg class="st" style=${{ width: size, height: size }} viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="var(--red)"/><path d="M12 6.5v7M12 17v.5" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/></svg>`;
  return html`<svg class="st" style=${{ width: size, height: size }} viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5" fill="none" stroke="var(--faint)" stroke-width="2" stroke-dasharray="3 3"/></svg>`;
};
export const StatusBadge = ({ status }) => html`<span class="badge" style=${{ color: status === 'open' ? 'var(--muted)' : statusColor[status] }}>
  <${StatusIcon} status=${status} /> ${C.StatusLabel[status]}</span>`;

export const Card = ({ title, icon, tint, children, right }) => html`<div>
  <div class="card-t">${icon ? html`<${Icon} n=${icon} color=${tint || 'var(--brand)'} />` : null}${title}<span class="spacer"></span>${right}</div>
  <div class="card">${children}</div></div>`;

let listSeq = 0;
/// Eingabefeld mit Auswahlliste (frei editierbar) – wie ComboField
export function Combo({ value, options, unit, onInput, width, placeholder }) {
  const id = options && options.length ? 'dl' + (++listSeq) : null;
  return html`<span class="combo" style=${width ? { width: width + 'px' } : {}}>
    <input class="f" value=${value || ''} list=${id} placeholder=${placeholder || ''} onInput=${(e) => onInput(e.target.value)} />
    ${unit ? html`<span class="u">${unit}</span>` : null}
    ${id ? html`<datalist id=${id}>${options.map((o) => html`<option value=${o} />`)}</datalist>` : null}
  </span>`;
}
/// Segmentierte Auswahl; values = [[wert, text, klasse]]
export function Seg({ value, values, onChange }) {
  return html`<span class="seg">${values.map(([v, t, cls]) => html`<button class=${(value === v ? 'on ' : '') + (cls || '')} onClick=${() => onChange(v)}>${t}</button>`)}</span>`;
}
export const ioValues = [['', '–'], ['i.O.', 'i.O.', 'ok'], ['n.i.O.', 'n.i.O.', 'bad']];
export function Select({ value, options, onChange, width }) {
  return html`<select class="f" style=${width ? { width: width + 'px' } : {}} value=${value} onChange=${(e) => onChange(e.target.value)}>
    ${options.map((o) => (Array.isArray(o) ? html`<option value=${o[0]}>${o[1]}</option>` : html`<option value=${o}>${o}</option>`))}</select>`;
}

export function Metric({ value, label, icon, tint }) {
  return html`<div class="metric"><span class="ic" style=${{ background: `color-mix(in srgb, ${tint} 14%, transparent)` }}><${Icon} n=${icon} color=${tint} size="16" /></span>
    <div><b>${value}</b><span>${label}</span></div></div>`;
}

export function Menu({ x, y, items, close }) {
  const maxY = window.innerHeight - 20 - items.length * 28;
  return html`<div class="overlay" style=${{ background: 'transparent', padding: 0 }} onMouseDown=${close} onContextMenu=${(e) => { e.preventDefault(); close(); }}>
    <div class="menu" style=${{ left: Math.min(x, window.innerWidth - 260) + 'px', top: Math.max(8, Math.min(y, maxY)) + 'px' }} onMouseDown=${(e) => e.stopPropagation()}>
      ${items.map((it) => (it === '-' ? html`<div class="sep"></div>`
        : html`<button disabled=${it.disabled} class=${it.danger ? 'danger' : ''} onClick=${() => { close(); it.action(); }}>${it.label}</button>`))}
    </div></div>`;
}
