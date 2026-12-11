// Kurzprotokoll als HTML (Report.swift); im Hauptprozess per Chromium-Druck zu einem A4-Quer-PDF
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./core'));
  else root.Report = factory(root.Core);
})(this, function (C) {
  const { Eval, StatusText, Checklist, DeviceData, allNodes, S } = C;
  const esc = (s) => (s == null ? '' : String(s)).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  const statusCell = (s) => {
    const color = s === 'ok' ? '#1a7f37' : s === 'fail' ? '#c62828' : '#777777';
    return `<td style="color:${color};font-weight:bold">${StatusText[s]}</td>`;
  };
  const v = (p, k) => (p[k] ? esc(p[k]) : '—');

  function addDefects(checks, defects, location) {
    const fails = checks.filter((c) => c.status === 'fail');
    const own = fails.filter((c) => c.label !== 'Bewertung Prüfgerät');
    for (const c of own) defects.push(`${esc(location)}: ${esc(c.label)} ${esc(c.value)} (Grenzwert ${esc(c.limit)})`);
    if (!own.length) { const d = fails.find((c) => c.label === 'Bewertung Prüfgerät'); if (d) defects.push(`${esc(location)}: Prüfgerät meldet ${esc(d.value)}`); }
  }
  function contractor() {
    const f = S('an.firma') || '';
    if (!f) return '';
    const addr = [S('an.anschrift'), S('an.plzort'), S('an.telefon')].filter((x) => x).map(esc).join(' · ');
    return `<p><b>Auftragnehmer:</b> ${esc(f)}${addr ? ' · ' + addr : ''}</p>`;
  }
  function checklists(p) {
    let h = '';
    for (const list of Checklist.lists) {
      const rows = Checklist.items[list].map((item) => {
        const val = p[Checklist.key(list, item)];
        if (!val) return null;
        const color = (val === 'n.i.O.' || val === 'nein') ? '#c62828' : (val === 'entfällt' ? '#777777' : '#1a7f37');
        return `<tr><td>${esc(item)}</td><td style="color:${color};font-weight:bold;width:60pt">${esc(val)}</td></tr>`;
      }).filter(Boolean);
      if (rows.length) h += `<h3>${Checklist.title[list]}</h3><table>` + rows.join('') + '</table>';
    }
    return h;
  }
  function rcdRow(n, defects, location) {
    const p = n.props, checks = Eval.checks(n);
    addDefects(checks, defects, location);
    let desc = `RCD Typ ${v(p, 'typ')}, IΔN ${v(p, 'idn')} mA, ${v(p, 'inenn')} A`;
    if (p.pole) desc += `, ${esc(p.pole)}-polig`;
    const meas = `IΔ ${v(p, 'ia')} mA · tA ${v(p, 'ta')} ms · UΔN ${v(p, 'ul')} V · Prüftaste ${v(p, 'taste')}`;
    return `<tr class="rcd"><td>FI</td><td>${esc(n.name)}</td><td colspan="2">${desc}</td><td colspan="8">${meas}</td>${statusCell(Eval.statusOf(checks))}</tr>`;
  }
  function circuitRow(n, defects, location, rcd) {
    const p = n.props, checks = Eval.checks(n);
    addDefects(checks, defects, location);
    let leitung = `${v(p, 'leitung')} ${v(p, 'adern')}×${v(p, 'querschnitt')}`;
    if (p.pe) leitung += '/' + esc(p.pe);
    let schutz = `${v(p, 'char')}${v(p, 'inenn')}`;
    if (rcd) schutz += ' + ' + esc(rcd.name);
    return `<tr><td>${v(p, 'nr')}</td><td>${esc(n.name)}</td><td>${leitung}</td><td>${schutz}</td>`
      + `<td>${v(p, 'rlo')}</td><td>${v(p, 'riso')}</td><td>${v(p, 'zs')}</td><td>${v(p, 'ik')}</td><td>${v(p, 'zln')}</td><td>${v(p, 'ikln')}</td>`
      + `<td>${v(p, 'sicht')}</td><td>${v(p, 'erprobung')}</td>${statusCell(Eval.statusOf(checks))}</tr>`;
  }

  function html(customer) {
    const p = customer.props;
    let h = `<html><head><meta charset="utf-8"><style>
@page { size: A4 landscape; margin: 36pt; }
body { font-family: Helvetica, Arial, sans-serif; font-size: 9pt; color: #111; margin: 0; }
h1 { font-size: 16pt; margin: 0 0 4pt 0; }
h2 { font-size: 12pt; margin: 14pt 0 4pt 0; }
h3 { font-size: 10pt; margin: 10pt 0 4pt 0; }
table { border-collapse: collapse; width: 100%; }
td, th { border: 1px solid #999; padding: 2pt 4pt; text-align: left; }
th { background: #e8e8e8; font-size: 8pt; }
tr { page-break-inside: avoid; }
.rcd td { background: #f3f6fb; }
.small { font-size: 7.5pt; color: #555; }
</style></head><body>
<h1>Prüfprotokoll Elektrische Anlage</h1>
<div class="small">nach DIN VDE 0100-600 / DIN VDE 0105-100 · Protokoll-Nr. ${v(p, 'protokollnr')}</div><br>
${contractor()}
<table>
<tr><th>Kunde</th><td>${esc(customer.name)}</td><th>Prüfdatum</th><td>${v(p, 'datum')}</td></tr>
<tr><th>Adresse</th><td>${v(p, 'adresse')} ${esc(p.plz)} ${esc(p.ort)}</td><th>Prüfer</th><td>${v(p, 'pruefer')}</td></tr>
<tr><th>Ansprechpartner</th><td>${v(p, 'ansprechpartner')}</td><th>Messgerät</th><td>${v(p, 'messgeraet')}</td></tr>
<tr><th>Auftrags-Nr.</th><td>${v(p, 'auftrag')}</td><th>Prüfgrund</th><td>${v(p, 'pruefgrund')}</td></tr>
<tr><th>Netzform</th><td>${v(p, 'netz')}</td><th>Nennspannung</th><td>${v(p, 'spannung')} V</td></tr>
<tr><th>Prüfung Beginn</th><td>${v(p, 'beginn')}</td><th>Prüfung Ende</th><td>${v(p, 'ende')}</td></tr>
<tr><th>Messgerät kalibriert bis</th><td>${v(p, 'kalibrierung')}</td><th>Nächste Prüfung</th><td>${v(p, 'naechste')}</td></tr>
</table>`;
    const defects = [];
    const walk = (n, path) => {
      if (n.kind === 'verteiler') {
        h += `<h3>${esc(path.concat([n.name]).join(' › '))}`;
        if (n.props.ort) h += ` – ${esc(n.props.ort)}`;
        h += '</h3><table><tr><th>Nr.</th><th>Stromkreis</th><th>Leitung</th><th>Schutzorgan</th>'
          + '<th>RLO [Ω]</th><th>RISO [MΩ]</th><th>Zs [Ω]</th><th>Ik L-PE [A]</th><th>ZL-N [Ω]</th><th>Ik L-N [A]</th>'
          + '<th>Besicht.</th><th>Erprob.</th><th>Ergebnis</th></tr>';
        for (const item of n.children) {
          if (item.kind === 'rcd') {
            h += rcdRow(item, defects, `${n.name} / ${item.name}`);
            for (const sk of item.children) if (sk.kind === 'stromkreis') h += circuitRow(sk, defects, `${n.name} / ${sk.name}`, item);
          } else if (item.kind === 'stromkreis') h += circuitRow(item, defects, `${n.name} / ${item.name}`, null);
        }
        h += '</table>';
        return;
      }
      for (const c of n.children) walk(c, path.concat([n.name]));
    };
    for (const c of customer.children) walk(c, []);

    h += checklists(p);
    for (const list of Checklist.lists) {
      if (list === 'protokollierung') continue;
      for (const item of Checklist.items[list]) if (p[Checklist.key(list, item)] === 'n.i.O.') defects.push(`${Checklist.title[list]}: ${esc(item)} nicht in Ordnung`);
    }
    const reps = allNodes(customer).flatMap((n) => DeviceData.reports(n).map((r) => [n.name, r]));
    if (reps.length) {
      h += '<h3>Dokumentationstexte (Prüfgerät)</h3><table><tr><th>Objekt</th><th>Art</th><th>Datum</th><th>Text</th></tr>';
      for (const [name, r] of reps) h += `<tr><td>${esc(name)}</td><td>${esc(r.type)}</td><td>${esc(r.date)}</td><td>${esc(r.text)}</td></tr>`;
      h += '</table>';
    }
    const remarks = allNodes(customer).map((n) => (n.props.bemerkung ? (n.kind === 'kunde' ? esc(n.props.bemerkung) : `${esc(n.name)}: ${esc(n.props.bemerkung)}`) : null)).filter(Boolean);
    if (remarks.length) h += '<h3>Bemerkungen</h3><ul>' + remarks.map((r) => `<li>${r}</li>`).join('') + '</ul>';
    h += `<h2>Ergebnis</h2><table><tr><th>Gesamtergebnis</th>${statusCell(Eval.subtreeStatus(customer))}</tr></table>`;
    if (defects.length) h += '<h3>Festgestellte Mängel</h3><ul>' + defects.map((d) => `<li>${d}</li>`).join('') + '</ul>';
    const ort = p.protokollort ? p.protokollort + ', ' : '';
    h += `<br><br><table><tr><td style="height:36pt;vertical-align:bottom">${esc(ort)}${esc(p.ende != null ? p.ende : p.datum)}<br>Ort, Datum</td>
<td style="vertical-align:bottom">Unterschrift Prüfer</td><td style="vertical-align:bottom">Unterschrift Auftraggeber</td></tr></table>
<p class="small">Die automatische Bewertung verwendet vereinfachte Grenzwerte. Die Beurteilung und
Verantwortung liegt bei der prüfenden Elektrofachkraft.</p></body></html>`;
    return h;
  }
  return { html, esc };
});
