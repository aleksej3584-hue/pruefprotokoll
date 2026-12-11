/* Gemeinsame Logik (Hauptprozess und Oberfläche): Datenmodell, Auswahllisten, Bewertung,
   Gerätemessungen, Messwerttabelle, Inhalt "Verteiler Prüfung".
   1:1 aus der Mac-App (Model.swift, Catalog.swift, Evaluation.swift, Measurements.swift,
   ETCReport.swift, VerteilerPruefung.swift) übertragen, damit Daten und PDFs gleich bleiben. */
(function (root, factory) {
  const m = factory();
  if (typeof module === 'object' && module.exports) module.exports = m;
  else root.Core = m;
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  // Einstellungen (entspricht UserDefaults der Mac-App); wird von außen gesetzt
  const settings = {};
  function S(k) { const v = settings[k]; return v == null ? null : v; }

  function uuid() {
    if (typeof crypto !== 'undefined' && crypto.randomUUID) return crypto.randomUUID().toUpperCase();
    return require('crypto').randomUUID().toUpperCase();
  }
  const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  const nonEmpty = (s) => (s == null || s === '' ? null : s);
  const pad = (n, w) => String(n).padStart(w, '0');

  function dateDE(d = new Date()) { return `${pad(d.getDate(), 2)}.${pad(d.getMonth() + 1, 2)}.${d.getFullYear()}`; }
  function stamp(d = new Date()) {
    return `${d.getFullYear()}${pad(d.getMonth() + 1, 2)}${pad(d.getDate(), 2)}${pad(d.getHours(), 2)}${pad(d.getMinutes(), 2)}${pad(d.getSeconds(), 2)}`;
  }
  /// "dd.MM.yyyy HH:mm:ss" → Date
  function parseDT(s) {
    const m = /^(\d{2})\.(\d{2})\.(\d{4}) (\d{2}):(\d{2}):(\d{2})$/.exec(s || '');
    if (!m) return null;
    return new Date(+m[3], +m[2] - 1, +m[1], +m[4], +m[5], +m[6]);
  }
  function parseD(s) {
    const m = /^(\d{1,2})\.(\d{1,2})\.(\d{4})$/.exec((s || '').trim());
    if (!m) return null;
    return new Date(+m[3], +m[2] - 1, +m[1]);
  }

  // Swift Double(String): nur eine vollständige Zahl
  function dbl(s) {
    if (s == null) return null;
    if (!/^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$/.test(s)) return null;
    return parseFloat(s);
  }

  // ---------------------------------------------------------------- Katalog
  const Catalog = {
    leitungsarten: ['NYM-J', 'NYM-O', 'NYM(N)', 'NYIF-J', 'NYIFY-J', 'NHXMH-J', 'NHXMH-O', 'NYM-J (Erdkabel ungeeignet)',
      'NYY-J', 'NYY-O', 'NYCWY', 'NYCY', 'NAYY-J', 'NAYY-O', 'NAYCWY', 'NA2XY', 'N2XY', 'N2XH-J', 'N2XCH',
      'NHXH-J E30', 'NHXH-J E90', '(N)HXH-J', '2XFGY',
      'H07V-U', 'H07V-R', 'H07V-K', 'H05V-U', 'H05V-K', 'H07Z-K', 'H07Z1-K', 'H07V2-K',
      'H03VV-F', 'H05VV-F', 'H05RR-F', 'H05RN-F', 'H07RN-F', 'H07BQ-F', 'H05BQ-F', 'H05SJ-K', 'H07ZZ-F',
      'NSSHÖU', 'NSHTÖU', 'Ölflex Classic 110', 'Ölflex Classic 110 CY', 'Ölflex Robust', 'ÖLFLEX FD',
      'LiYY', 'LiYCY', 'J-Y(St)Y', 'JE-Y(St)Y', 'Cat.7 S/FTP',
      'H1Z2Z2-K', 'PV1-F', 'EV Ladekabel Mode 3', 'UNBEK.'],
    querschnitte: ['0,5', '0,75', '1,0', '1,5', '2,5', '4,0', '6,0', '10', '16', '25', '35', '50', '70',
      '95', '120', '150', '185', '240', '300', '400'],
    adern: ['1', '2', '3', '4', '5', '7', '10', '12', '14', '19', '24', '30', '37', '61'],
    charakteristik: ['B/L', 'C/G', 'D', 'K', 'Z', 'E', 'A', 'H',
      'gL/gG <0.2s', 'gL/gG <0.4s', 'gL/gG <1s', 'gL/gG <5s',
      'NH gG <0.4s', 'NH gG <5s', 'NEOZED D0 gG <0.4s', 'NEOZED D0 gG <5s', 'DIAZED D gG <0.4s', 'DIAZED D gG <5s',
      'aM (Motorschutz)', 'gR (Halbleiter)', 'Motorschutzschalter', 'SLS (selektiver HLS)', '1.6', '3.5', '13'],
    nennstrom: ['0,5', '1,0', '1,6', '2,0', '3,0', '4,0', '6,0', '8,0', '10', '13', '16', '20', '25', '32',
      '35', '40', '50', '63', '80', '100', '125', '160', '200', '224', '250', '315', '355', '400', '500', '630'],
    rcdTyp: ['AC', 'A', 'F', 'B', 'B+', 'EV', 'MI', 'A-EV', 'A SI', 'F SI'],
    rcdIdn: ['6', '10', '30', '100', '300', '500', '1000'],
    rcdIn: ['6', '10', '13', '16', '20', '25', '32', '40', '63', '80', '100', '125'],
    rcdArt: ['RCD', 'RCD Selektiv', 'G/R (VSK)', 'SRCD', 'PRCD-S', 'PRCD-K', 'RCBO', 'RCBO Selektiv',
      'AFDD + RCBO', 'RCMB', 'RDC-DD'],
    rcdPole: ['2', '4'],
    netzformen: ['TN-C-S', 'TN-S', 'TN-C', 'TT', 'IT'],
    spannungen: ['230', '400', '230/400', '500', '690', '24', '42', '110'],
    pruefgruende: ['Neuanlage', 'Erweiterung', 'Änderung', 'Instandsetzung', 'Wiederholung / E-Check',
      'DIN VDE 0105-100', 'DIN VDE 0100-600', 'DIN VDE 0829 / EN 50090', 'DGUV Vorschrift 3',
      'Wiederholungsprüfung DGUV V3', 'Übergabe an Betreiber', 'Sonstiges'],
    checks: [
      { tag: 'CIRCUIT', attr: 'characteristic', list: '8', label: 'LS / Sicherung' },
      { tag: 'CIRCUIT', attr: 'nominalcurrent', list: '7', label: 'Nennstrom Stromkreis' },
      { tag: 'CIRCUIT', attr: 'crosssection', list: '10', label: 'Querschnitt' },
      { tag: 'CIRCUIT', attr: 'numberofconduction', list: '11', label: 'Leiteranzahl' },
      { tag: 'CIRCUIT', attr: 'typeofconduction', list: '9', label: 'Leitungsart' },
      { tag: 'RCD', attr: 'type', list: '3', label: 'FI-Typ' },
      { tag: 'RCD', attr: 'nominalfaultcurrent', list: '0', label: 'IΔN' },
      { tag: 'RCD', attr: 'nominalcurrent', list: '2', label: 'FI-Nennstrom' },
      { tag: 'RCD', attr: 'characteristic', list: '1', label: 'FI-Art' },
      { tag: 'ELECTRICALEQUIPMENT', attr: 'type', list: '46', label: 'Betriebsmittel' },
      { tag: 'ELECTRICALEQUIPMENT', attr: 'typeofconduction', list: '9', label: 'Leitungsart' },
      { tag: 'ELECTRICALEQUIPMENT', attr: 'crosssection', list: '10', label: 'Querschnitt' },
      { tag: 'ELECTRICALEQUIPMENT', attr: 'numberofconduction', list: '11', label: 'Leiteranzahl' },
    ],
    extendable: new Set(['9', '46', '10', '11', '0']),
    deviceText(value, deviceItems) {
      const v = value.trim();
      if (deviceItems.includes(v)) return v;
      const aliases = {
        'B': 'B/L', 'L': 'B/L', 'C': 'C/G', 'G': 'C/G',
        'NH gG <0.4s': 'gL/gG <0.4s', 'NH gG <5s': 'gL/gG <5s',
        'NEOZED D0 gG <0.4s': 'gL/gG <0.4s', 'NEOZED D0 gG <5s': 'gL/gG <5s',
        'DIAZED D gG <0.4s': 'gL/gG <0.4s', 'DIAZED D gG <5s': 'gL/gG <5s',
        'gG': 'gL/gG <5s', 'gL': 'gL/gG <5s', 'RCD S': 'RCD Selektiv', 'S': 'RCD Selektiv',
        'A SI': 'A', 'F SI': 'F', 'A-EV': 'A', 'RCBO Selektiv': 'RCBO', 'AFDD + RCBO': 'RCBO',
      };
      const a = aliases[v];
      if (a && deviceItems.includes(a)) return a;
      const number = (s) => {
        const t = s.replace(/,/g, '.').replace(/^[^0-9.]+|[^0-9.]+$/g, '');
        return dbl(t);
      };
      const n = number(v);
      if (n != null) { const hit = deviceItems.find((x) => number(x) === n); if (hit != null) return hit; }
      return null;
    },
  };

  // ---------------------------------------------------------------- Strukturtypen
  const KINDS = ['kunde', 'gebaeude', 'verteiler', 'rcd', 'stromkreis', 'betriebsmittel', 'objekt'];
  const KindTitle = { kunde: 'Kunde', gebaeude: 'Gebäude', verteiler: 'Verteiler', rcd: 'RCD (FI)', stromkreis: 'Stromkreis', betriebsmittel: 'Betriebsmittel', objekt: 'Objekt' };
  const ChildKinds = { kunde: ['gebaeude', 'verteiler'], gebaeude: ['verteiler'], verteiler: ['rcd', 'stromkreis'], rcd: ['stromkreis'], stromkreis: ['betriebsmittel'], betriebsmittel: [], objekt: [] };
  const betriebsmittelTypen = ['Steckdose', 'Wechselschalter', 'Ausschalter', 'Serienschalter', 'Auslass',
    'Leuchte', 'Taster', 'Dimmer', 'Notschalter', 'Nottaster', 'Rolladenschalter',
    'Rolladentaster', 'Schluesselschalter', 'Schluesseltaster', 'Zeitschalter',
    'Bewegungsmelder', 'Geraetesteckdose', 'Telefonanschluss', 'TV-Steckdose',
    'EDV-Steckdose', 'Sprechstelle', 'Klingel', 'EIB-Aktor', 'EIB-Sensor',
    'Wasserkocher', 'Verteiler', 'Ladesäule'];
  Catalog.betriebsmittel = betriebsmittelTypen.concat(['CEE-Steckdose 16A', 'CEE-Steckdose 32A', 'CEE-Steckdose 63A', 'Herd', 'Kochfeld', 'Backofen',
    'Geschirrspüler', 'Waschmaschine', 'Trockner', 'Durchlauferhitzer', 'Boiler', 'Wärmepumpe', 'Klimagerät',
    'Wallbox', 'PV-Wechselrichter', 'Batteriespeicher', 'Rauchmelder', 'Außenleuchte', 'Unterverteiler',
    'Motor', 'Pumpe', 'Lüfter', 'Heizung', 'Rollladenmotor', 'Torantrieb', 'Netzwerkschrank', 'Sonstiges']);
  const maengel = ['Abdeckung schadhaft', 'Abdeckung fehlt', 'Betriebsmittel nicht ordnungsgemäß eingebaut',
    'Betriebsmittelbezeichnung fehlt', 'Gehäuse defekt', 'Anlage verschmutzt / Lüftung behindert',
    'Betriebsmittel falsch', 'Zugänglichkeit nicht gewährleistet', 'Mechanischer Schutz fehlt',
    'Verbindung unsachgemäß', 'Wärmeschaden', 'Brandschutz fehlt',
    'Material für Umgebungstemperatur nicht geeignet', 'Brandschottung fehlt',
    'Überstromschutz falsch eingestellt', 'Dokumentation unvollständig',
    'Dokumentation nicht aktualisiert', 'N-Leiter fehlt', 'Plombierung fehlt',
    'Messbedingungen waren nicht vorteilhaft', 'Messwert hat sich verschlechtert',
    'Prüfobjekt war nicht auffindbar', 'Stolpergefahr'];
  const standorte = ['Wohnzimmer', 'Küche', 'Bad', 'Büro', 'Flur', 'Gästezimmer', 'Garage', 'Speicher', 'Kinderzimmer', 'Werkstatt', 'Outdoor'];

  function sllValues(id) { return (S('sll.' + id) || []).filter((x) => x); }

  function F(key, label, o = {}) { return { key, label, unit: o.unit || '', options: o.options || [], measurement: !!o.measurement }; }

  function fields(kind) {
    const ok = ['i.O.', 'n.i.O.'];
    const orte = sllValues(64).length ? sllValues(64) : standorte;
    switch (kind) {
      case 'kunde': return [
        F('adresse', 'Straße'), F('plz', 'PLZ'), F('ort', 'Ort'), F('telefon', 'Telefon'), F('mail', 'E-Mail'),
        F('ansprechpartner', 'Ansprechpartner'), F('auftrag', 'Auftrags-Nr.'),
        F('pruefgrund', 'Prüfgrund', { options: ['Neuanlage', 'Erweiterung', 'Änderung', 'Instandsetzung', 'Wiederholung / E-Check',
          'DIN VDE 0105-100', 'DIN VDE 0100-600', 'DIN VDE 0829 / EN 50090', 'DGUV Vorschrift 3', 'Sonstiges'] }),
        F('anlage', 'Anlage'), F('zaehlernr', 'Zählernummer'), F('zaehlerstand', 'Zählerstand', { unit: 'kWh' }),
        F('evu', 'VNB (EVU)'), F('netz', 'Netzform', { options: Catalog.netzformen }),
        F('spannung', 'Nennspannung', { unit: 'V', options: Catalog.spannungen }),
        F('frequenz', 'Netzfrequenz', { unit: 'Hz', options: ['50', '60'] }),
        F('norm', 'Durchgeführt nach', { options: ['DIN VDE 0105', 'DIN VDE 0100 Teil 600', 'UVV Elektrische Anlagen und Betriebsmittel DGUV Vorschrift 3', 'Sonstige'] }),
        F('pruefer', 'Prüfer', { options: sllValues(24) }), F('datum', 'Prüfdatum'),
        F('messgeraet', 'Messgerät (Typ / Serien-Nr.)'), F('kalibrierung', 'Messgerät kalibriert bis'),
        F('protokollnr', 'Protokoll-Nr.'), F('beginn', 'Prüfung Beginn'), F('ende', 'Prüfung Ende'),
        F('naechste', 'Nächste Prüfung'), F('zyklus', 'Prüfzyklus', { unit: 'Monate', options: ['6', '12', '24', '48'] }),
        F('instandsetzung', 'Mängel instandsetzen bis'), F('protokollort', 'Ort (Unterschrift)'),
        F('bemerkung', 'Bemerkung', { options: maengel }),
        F('protokollvorlage', 'Protokollvorlage', { options: ['GMC-I VDE0100 Betriebsmittel', 'GMC-I VDE0100 Stromkreis'] }),
      ];
      case 'gebaeude': return [F('adresse', 'Straße'), F('plz', 'PLZ'), F('ort', 'Ort'),
        F('spannung', 'Netzspannung', { unit: 'V', options: ['230', '400'] }), F('bemerkung', 'Bemerkung')];
      case 'verteiler': return [F('ort', 'Einbauort', { options: orte }), F('bemerkung', 'Bemerkung', { options: maengel })];
      case 'rcd': return [
        F('typ', 'Typ', { options: Catalog.rcdTyp }), F('art', 'Charakteristik', { options: Catalog.rcdArt }),
        F('idn', 'Nennfehlerstrom IΔN', { unit: 'mA', options: Catalog.rcdIdn }),
        F('inenn', 'Nennstrom', { unit: 'A', options: Catalog.rcdIn }), F('pole', 'Polzahl', { options: ['2', '4'] }),
        F('ia', 'IΔ Auslösestrom', { unit: 'mA', measurement: true }), F('ta', 'tA Auslösezeit', { unit: 'ms', measurement: true }),
        F('ul', 'UΔN Berührungsspg.', { unit: 'V', measurement: true }), F('taste', 'Prüftaste', { options: ok, measurement: true }),
      ];
      case 'stromkreis': return [
        F('nr', 'Nr.'), F('leitung', 'Leiterart', { options: Catalog.leitungsarten }), F('adern', 'Leiteranzahl', { options: Catalog.adern }),
        F('querschnitt', 'Leiterquerschnitt', { unit: 'mm²', options: Catalog.querschnitte }),
        F('pe', 'PE-Querschnitt (nur falls kleiner)', { unit: 'mm²', options: Catalog.querschnitte }),
        F('char', 'Charakteristik', { options: Catalog.charakteristik }), F('inenn', 'Nennstrom', { unit: 'A', options: Catalog.nennstrom }),
        F('bemerkung', 'Bemerkung', { options: maengel }),
        F('rlo', 'RLO Schutzleiter', { unit: 'Ω', measurement: true }), F('riso', 'RISO Isolation', { unit: 'MΩ', measurement: true }),
        F('zs', 'Zs Schleife L-PE', { unit: 'Ω', measurement: true }), F('ik', 'Ik L-PE', { unit: 'A', measurement: true }),
        F('zln', 'ZL-N Netz', { unit: 'Ω', measurement: true }), F('ikln', 'Ik L-N', { unit: 'A', measurement: true }),
        F('re', 'RE Erdung', { unit: 'Ω', measurement: true }), F('uln', 'Spannung L-N', { unit: 'V', measurement: true }),
        F('drehfeld', 'Drehfeld', { options: ['rechts', 'links', 'entfällt'], measurement: true }),
        F('sicht', 'Besichtigung', { options: ok, measurement: true }), F('erprobung', 'Erprobung', { options: ok, measurement: true }),
      ];
      case 'betriebsmittel': return [
        F('typ', 'Art/Typ', { options: Catalog.betriebsmittel }), F('ort', 'Standort', { options: orte }),
        F('leitung', 'Leiterart', { options: Catalog.leitungsarten }), F('adern', 'Leiteranzahl', { options: Catalog.adern }),
        F('querschnitt', 'Leiterquerschnitt', { unit: 'mm²', options: Catalog.querschnitte }),
      ];
      default: return [];
    }
  }

  function defaults(kind) {
    switch (kind) {
      case 'kunde': return { datum: dateDE(), spannung: '230', frequenz: '50', netz: 'TN-C-S', norm: 'DIN VDE 0100 Teil 600' };
      case 'gebaeude': return { spannung: '230' };
      case 'rcd': return { typ: 'A', art: 'RCD', idn: '30', inenn: '40', pole: '4' };
      case 'stromkreis': return { leitung: 'NYM-J', adern: '3', querschnitt: '1,5', char: 'B/L', inenn: '16' };
      case 'betriebsmittel': return { typ: 'Steckdose', leitung: 'NYM-J', adern: '3', querschnitt: '1,5' };
      default: return {};
    }
  }
  const measurementKeys = (kind) => fields(kind).filter((f) => f.measurement).map((f) => f.key);

  // ---------------------------------------------------------------- Knoten
  function makeNode(kind, name = '', props = {}, children = [], records = []) {
    return { id: uuid(), kind, name, props: Object.assign({}, props), children, records };
  }
  /// Knoten aus gespeicherten Daten (fehlende Felder ergänzen, wie der Swift-Decoder)
  function normalizeNode(n) {
    return {
      id: n.id || uuid(), kind: n.kind, name: n.name || '', props: n.props || {},
      children: (n.children || []).map(normalizeNode), records: n.records || [],
    };
  }
  function allNodes(n) { const out = [n]; for (const c of n.children) out.push(...allNodes(c)); return out; }
  function isContainer(n) {
    return n.kind === 'verteiler' || (n.kind === 'stromkreis' && n.children.some((c) => c.kind === 'rcd' || c.kind === 'stromkreis'));
  }
  function clone(x) { return JSON.parse(JSON.stringify(x)); }
  function reIdentified(n, clearMeasurements) {
    const c = clone(n);
    (function walk(x) {
      x.id = uuid();
      if (clearMeasurements) {
        for (const k of measurementKeys(x.kind)) delete x.props[k];
        x.records = [];
        for (const k of Object.keys(x.props)) if (k.startsWith('chk.')) delete x.props[k];
      }
      x.children.forEach(walk);
    })(c);
    return c;
  }
  function renumber(n, next) {
    n.props.ident = pad(next.v, 8); next.v += 1;
    for (const c of n.children) renumber(c, next);
  }
  function find(id, nodes) {
    for (const n of nodes) { if (n.id === id) return n; const f = find(id, n.children); if (f) return f; }
    return null;
  }
  function pathTo(id, nodes) {
    for (const n of nodes) {
      if (n.id === id) return [n];
      const p = pathTo(id, n.children); if (p) return [n].concat(p);
    }
    return null;
  }
  function removeNode(id, nodes) {
    const i = nodes.findIndex((n) => n.id === id);
    if (i >= 0) { nodes.splice(i, 1); return true; }
    for (const n of nodes) if (removeNode(id, n.children)) return true;
    return false;
  }

  /// Datenbestand mit allen Bearbeitungsfunktionen (Store.swift); arbeitet direkt auf `roots`
  class Store {
    constructor(roots = []) { this.roots = roots; }
    node(id) { return find(id, this.roots); }
    ancestors(id) { const p = pathTo(id, this.roots); return p ? p.slice(0, -1) : []; }
    customerOf(id) {
      if (!id) return null;
      const n = this.node(id); if (!n) return null;
      return this.ancestors(id).concat([n]).find((x) => x.kind === 'kunde') || null;
    }
    nextIdent() {
      let m = 0;
      for (const r of this.roots) for (const n of allNodes(r)) { const v = parseInt(n.props.ident, 10); if (!isNaN(v) && v > m) m = v; }
      return m + 1;
    }
    friendlyName(kind, parent) {
      const siblings = parent ? (this.node(parent) ? this.node(parent).children : this.roots) : this.roots;
      const next = (prefix) => {
        let i = siblings.filter((s) => s.kind === kind).length + 1;
        while (siblings.some((s) => s.name === prefix + i)) i++;
        return prefix + i;
      };
      switch (kind) {
        case 'kunde': { let name = 'Neuer Kunde', i = 2; while (this.roots.some((r) => r.name === name)) { name = 'Neuer Kunde ' + i; i++; } return name; }
        case 'gebaeude': return next('Gebäude ');
        case 'verteiler': return next('UV ');
        case 'rcd': return next('FI ');
        case 'stromkreis': return next('F');
        case 'betriebsmittel': return next('Steckdose ');
        default: return next('Objekt ');
      }
    }
    add(kind, parent) {
      const n = makeNode(kind, '', defaults(kind));
      n.props.ident = pad(this.nextIdent(), 8);
      n.name = this.friendlyName(kind, parent);
      if (kind === 'kunde') {
        if (nonEmpty(S('an.pruefer'))) n.props.pruefer = S('an.pruefer');
        if (nonEmpty(S('an.messgeraet'))) n.props.messgeraet = S('an.messgeraet');
        if (nonEmpty(S('an.ort'))) n.props.protokollort = S('an.ort');
        n.props.protokollnr = stamp();
      }
      if (kind === 'stromkreis') {
        let verteiler = null;
        if (parent) {
          const chain = [this.node(parent)].filter(Boolean).concat(this.ancestors(parent));
          verteiler = [...chain].reverse().find((x) => x.kind === 'verteiler') || null;
          // Swift: (… + ancestors).last { verteiler } → letzter in [parent, ancestors…]
          const all = chain.filter((x) => x.kind === 'verteiler');
          verteiler = all.length ? all[all.length - 1] : null;
        }
        const total = (verteiler ? allNodes(verteiler).filter((x) => x.kind === 'stromkreis' && !x.name.toLowerCase().startsWith('zuleitung')).length : 0) + 1;
        n.props.nr = String(total);
        n.name = 'F' + total;
      }
      if (parent) { const p = this.node(parent); if (p) p.children.push(n); } else this.roots.push(n);
      if (kind === 'verteiler') {
        const z = this.add('stromkreis', n.id);
        const zn = this.node(z);
        zn.name = 'Zuleitung'; Object.assign(zn.props, { nr: '0', adern: '5', querschnitt: '10', char: 'gL/gG <5s', inenn: '35' });
      }
      return n.id;
    }
    delete(id) { removeNode(id, this.roots); }
    duplicate(id, clearMeasurements) {
      const n = this.node(id); if (!n) return null;
      const copy = reIdentified(n, clearMeasurements);
      renumber(copy, { v: this.nextIdent() });
      copy.name += clearMeasurements ? ' (neue Prüfung)' : ' (Kopie)';
      if (clearMeasurements && copy.kind === 'kunde') copy.props.datum = defaults('kunde').datum;
      const anc = this.ancestors(id);
      if (anc.length) anc[anc.length - 1].children.push(copy); else this.roots.push(copy);
      return copy.id;
    }
    move(id, parent) {
      const n = this.node(id); if (!n || id === parent) return;
      if (allNodes(n).some((x) => x.id === parent)) return;
      if (!removeNode(id, this.roots)) return;
      const p = this.node(parent); if (p) p.children.push(n);
    }
    addCircuits(count, parent) { for (let i = 0; i < count; i++) this.add('stromkreis', parent); }
    markAllInspected(id) {
      const walk = (n) => {
        if (n.kind === 'stromkreis') for (const k of ['sicht', 'erprobung']) if (!n.props[k]) n.props[k] = 'i.O.';
        if (n.kind === 'rcd' && !n.props.taste) n.props.taste = 'i.O.';
        n.children.forEach(walk);
      };
      const n = this.node(id); if (n) walk(n);
    }
    refillFromDevice(id) {
      const walk = (n) => { DeviceData.fillFields(n, true); n.children.forEach(walk); };
      const n = this.node(id); if (n) walk(n);
    }
    /// Beim Laden: fehlende Identnummern, Platzhalternamen, Gerätedaten-Namen (wie Store.init)
    migrate() {
      let changed = false;
      if (this.roots.some((r) => allNodes(r).some((n) => n.props.ident == null))) {
        const next = { v: 1 }; for (const r of this.roots) renumber(r, next); changed = true;
      }
      const re = /^(Kunde|Gebäude|Verteiler|RCD|Stromkreis|Betriebsmittel|Objekt)[0-9]{7}$/;
      if (this.roots.some((r) => allNodes(r).some((n) => re.test(n.name)))) {
        changed = 'backup';
        const prefixes = { kunde: 'Kunde ', gebaeude: 'Gebäude ', verteiler: 'UV ', rcd: 'FI ', stromkreis: 'F', betriebsmittel: 'Betriebsmittel ', objekt: 'Objekt ' };
        const fix = (nodes) => {
          const used = new Set(nodes.map((n) => n.name));
          for (const n of nodes) {
            if (re.test(n.name)) {
              const prefix = prefixes[n.kind];
              let k = 1;
              if (n.kind === 'stromkreis') { const nr = parseInt(n.props.nr, 10); if (!isNaN(nr) && String(nr) === String(n.props.nr).trim()) k = nr; }
              while (used.has(prefix + k)) k++;
              n.name = prefix + k; used.add(n.name);
            }
            fix(n.children);
          }
        };
        fix(this.roots);
      }
      for (const r of this.roots) {
        if (r.props['etc.synthetic'] === '1' && !r.name.startsWith('Gerätedaten')) {
          const m = r.props.messgeraet || '';
          const i = m.indexOf('Serien-Nr. ');
          const serial = i >= 0 ? m.slice(i + 11).split(' ')[0] : '';
          const d = r.props.ende != null ? r.props.ende : r.props.datum;
          r.name = 'Gerätedaten' + (serial ? ' ' + serial : '') + (d != null ? ' vom ' + d : '');
          if (!changed) changed = true;
        }
      }
      return changed;
    }
    /// Gerätedatei-Import als neue Kunden (importETC) – `result` aus ETCFormat.read
    importETC(result) {
      const appOnly = {};
      for (const r of this.roots) for (const n of allNodes(r)) {
        const id = n.props['etc.id']; if (!id) continue;
        const keep = {};
        for (const k of ['pe', 'bemerkung']) if (n.props[k]) keep[k] = n.props[k];
        if (Object.keys(keep).length) appOnly[id] = keep;
      }
      const carry = (n) => {
        const keep = appOnly[n.props['etc.id']];
        if (n.props['etc.id'] != null && keep) for (const k in keep) if (!n.props[k]) n.props[k] = keep[k];
        n.children.forEach(carry);
      };
      result.nodes.forEach(carry);
      const next = { v: this.nextIdent() };
      const added = result.nodes.map((n) => { const c = reIdentified(n, false); renumber(c, next); return c; });
      this.roots.push(...added);
      return { count: added.length, device: result.device };
    }
    static deviceKey(n) {
      if (n.props['etc.id']) return n.props['etc.id'];
      const ident = parseInt(n.props.ident, 10);
      if (isNaN(ident)) return null;
      return (ETC.idPrefix[ETC.tag(n)] || 'X') + pad(ident, 7);
    }
    /// Gerätedaten in Vorhandenes übernehmen (importDevice)
    importDevice(result) {
      const r = this.roots;
      const next = { v: this.nextIdent() };
      const out = [];
      let added = 0, meas = 0;
      const keyIndex = (nodes) => {
        const d = {};
        const walk = (n, path) => { const k = Store.deviceKey(n); if (k) d[k] = path; n.children.forEach((c, i) => walk(c, path.concat([i]))); };
        nodes.forEach((n, i) => walk(n, [i]));
        return d;
      };
      const get = (nodes, path) => { let n = nodes[path[0]]; for (const i of path.slice(1)) n = n.children[i]; return n; };
      const recKey = (x) => [x.name, attr(x, 'type') || '', attr(x, 'testdate') || '', attr(x, 'txt') || ''].join('|');
      const merge = (e, inc) => {
        const have = new Set(e.records.map(recKey));
        const fresh = inc.records.filter((x) => !have.has(recKey(x)));
        e.records.push(...fresh);
        meas += fresh.filter((x) => x.name === 'MEASUREMENT').length;
        for (const k in inc.props) if (k.startsWith('etc.') && k !== 'etc.synthetic') e.props[k] = inc.props[k];
        for (const m of ETC.maps(inc.kind)) { const v = inc.props[m.key]; if (v) e.props[m.key] = v; }
        if (inc.kind === 'stromkreis' && inc.props.nr) e.props.nr = inc.props.nr;
        e.name = inc.name;
        if (fresh.length) DeviceData.fillFields(e, true);
        for (const c of inc.children) {
          const ck = Store.deviceKey(c);
          let i = e.children.findIndex((x) => ck != null && Store.deviceKey(x) === ck);
          if (i < 0) i = e.children.findIndex((x) => x.kind === c.kind && x.name === c.name);
          if (i >= 0) merge(e.children[i], c);
          else {
            const n = reIdentified(c, false); renumber(n, next);
            added += allNodes(n).length;
            meas += allNodes(n).flatMap((x) => x.records).filter((x) => x.name === 'MEASUREMENT').length;
            e.children.push(n);
          }
        }
      };
      for (const inc of result.nodes) {
        added = 0; meas = 0;
        const idx = keyIndex(r);
        let target = null;
        if (inc.props['etc.synthetic'] === '1') {
          for (const c of inc.children) { const k = Store.deviceKey(c); if (k && idx[k]) { target = idx[k][0]; break; } }
          if (target == null) { const t = r.findIndex((x) => x.props['etc.synthetic'] === '1' && x.props.messgeraet === inc.props.messgeraet); if (t >= 0) target = t; }
          if (target != null) {
            for (const c of inc.children) {
              const k = Store.deviceKey(c); const p = k ? keyIndex(r)[k] : null;
              if (p && p[0] === target) merge(get(r, p), c);
              else {
                const i = r[target].children.findIndex((x) => x.kind === c.kind && x.name === c.name);
                if (i >= 0) merge(r[target].children[i], c);
                else {
                  const n = reIdentified(c, false); renumber(n, next);
                  added += allNodes(n).length;
                  meas += allNodes(n).flatMap((x) => x.records).filter((x) => x.name === 'MEASUREMENT').length;
                  r[target].children.push(n);
                }
              }
            }
          }
        } else {
          const k = Store.deviceKey(inc); const p = k ? idx[k] : null;
          if (p && p.length === 1) { target = p[0]; merge(r[p[0]], inc); }
          else { const i = r.findIndex((x) => x.kind === 'kunde' && x.name === inc.name); if (i >= 0) { target = i; merge(r[i], inc); } }
        }
        if (target != null) {
          const d = DeviceData.latestDate(r[target]); if (d) r[target].props.ende = d;
          if (!r[target].props.messgeraet && inc.props.messgeraet != null) r[target].props.messgeraet = inc.props.messgeraet;
          out.push({ customer: r[target].name, newObjects: added, measurements: meas, createdCustomer: false });
        } else {
          const n = reIdentified(inc, false); renumber(n, next); r.push(n);
          out.push({ customer: n.name, newObjects: allNodes(n).length,
            measurements: allNodes(n).flatMap((x) => x.records).filter((x) => x.name === 'MEASUREMENT').length, createdCustomer: true });
        }
      }
      return out;
    }
  }

  function filterTree(nodes, q) {
    q = (q || '').trim().toLowerCase();
    if (!q) return nodes;
    const out = [];
    for (const n of nodes) {
      const hit = n.name.toLowerCase().includes(q) || Object.keys(n.props).some((k) => !k.startsWith('etc.') && String(n.props[k]).toLowerCase().includes(q));
      const kids = filterTree(n.children, q);
      if (hit || kids.length) out.push(Object.assign({}, n, { children: hit && !kids.length ? n.children : kids }));
    }
    return out;
  }

  // ---------------------------------------------------------------- ETC-Zuordnung
  const ETC = {
    kindForTag(tag) {
      return ({ CUSTOMER: 'kunde', BUILDING: 'gebaeude', DISTRIBUTIONCABINET: 'verteiler', RCD: 'rcd', CIRCUIT: 'stromkreis', MACHINE: 'stromkreis', ELECTRICALEQUIPMENT: 'betriebsmittel' })[tag] || 'objekt';
    },
    tag(n) {
      const t = n.props['etc.tag']; if (t) return t;
      return ({ kunde: 'CUSTOMER', gebaeude: 'BUILDING', verteiler: 'DISTRIBUTIONCABINET', rcd: 'RCD', stromkreis: 'CIRCUIT', betriebsmittel: 'ELECTRICALEQUIPMENT', objekt: 'DEFINABLE' })[n.kind];
    },
    idPrefix: { CUSTOMER: 'C', BUILDING: 'B', DISTRIBUTIONCABINET: 'D', RCD: 'R', CIRCUIT: 'E', ELECTRICALEQUIPMENT: 'Q', MACHINE: 'M', PROPERTY: 'L', ROOM: 'R', DEVICE: 'G' },
    maps(kind) {
      const M = (key, attr, unit = '', decimal = false) => ({ key, attr, unit, decimal });
      switch (kind) {
        case 'kunde': return [M('adresse', 'adress'), M('plz', 'postcode'), M('ort', 'location'), M('telefon', 'phone'), M('mail', 'mail')];
        case 'gebaeude': return [M('adresse', 'adress'), M('plz', 'postcode'), M('ort', 'location'), M('spannung', 'mainsvoltage', 'V'), M('bemerkung', 'notice')];
        case 'verteiler': return [M('bemerkung', 'notice')];
        case 'rcd': return [M('typ', 'type'), M('idn', 'nominalfaultcurrent', 'mA'), M('inenn', 'nominalcurrent', 'A', true), M('art', 'characteristic')];
        case 'stromkreis': return [M('leitung', 'typeofconduction'), M('adern', 'numberofconduction'), M('querschnitt', 'crosssection', '', true),
          M('char', 'characteristic'), M('inenn', 'nominalcurrent', 'A', true), M('bemerkung', 'notice')];
        case 'betriebsmittel': return [M('typ', 'type'), M('leitung', 'typeofconduction'), M('adern', 'numberofconduction'),
          M('querschnitt', 'crosssection', '', true), M('ort', 'location')];
        default: return [];
      }
    },
    alternates: { adress: 'street', postcode: 'zip', location: 'city' },
    fromFile(v, m) {
      let s = v.trim();
      if (m.unit && s.endsWith(m.unit)) s = s.slice(0, -m.unit.length);
      if (m.decimal) s = s.replace(/\./g, ',');
      return s;
    },
    toFile(v, m) {
      let s = (v || '').trim();
      if (!s) return '';
      if (m.decimal) s = s.replace(/,/g, '.');
      if (m.unit && !s.endsWith(m.unit)) s += m.unit;
      return s;
    },
    germanDate(iso) { const p = iso.split('-'); return p.length === 3 ? `${p[2]}.${p[1]}.${p[0]}` : iso; },
    labels: {
      adress: 'Straße', postcode: 'PLZ', location: 'Ort / Standort', country: 'Land',
      notice: 'Bemerkung', type: 'Typ', manufacturer: 'Hersteller', serialno: 'Seriennummer',
      yearofconstruction: 'Baujahr', protectionclass: 'Schutzklasse', nominalvoltage: 'Nennspannung',
      nominalcurrent: 'Nennstrom', nominalpower: 'Nennleistung', powerfactor: 'Leistungsfaktor',
      costunit: 'Kostenstelle', area: 'Fläche', length: 'Länge', width: 'Breite', height: 'Höhe',
      typeofconduction: 'Leiterart', numberofconduction: 'Leiteranzahl', crosssection: 'Leiterquerschnitt',
      characteristic: 'Charakteristik', mainsconnection: 'Netzanschluss', accesories: 'Zubehör',
      touchableparts: 'Berührbare Teile', appliedparts: 'Anwendungsteile', sign: 'Prüfzeichen',
      def01: 'Frei 1', def02: 'Frei 2', def03: 'Frei 3', def04: 'Frei 4', def05: 'Frei 5', def06: 'Frei 6',
    },
    tagTitles: {
      MACHINE: 'Maschine', GROUNDING: 'Erdung', INSTALLATION: 'Anlage', DEVICE: 'Gerät',
      PROPERTY: 'Liegenschaft', PLANE: 'Ebene', ROOM: 'Raum', DEFINABLE: 'Frei definierbar',
      AREA: 'Bereich', LOCATION: 'Standort', ELECTRICALPOTENTIAL: 'Potenzial',
      MEASURINGPOINT: 'Messpunkt', ESD: 'ESD',
    },
  };

  function dynamicFields(node) {
    const skip = new Set(['etc.tag', 'etc.order', 'etc.dbno', 'etc.id', 'etc.txt', 'etc.root', 'etc.rootattrs', 'etc.header', 'etc.dbattrs', 'etc.footer', 'etc.synthetic']);
    const order = (node.props['etc.order'] || '').split(',').filter((x) => x).map((x) => 'etc.' + x);
    const keys = order.filter((k) => node.props[k] != null && !skip.has(k));
    return [F('etc.tag', 'Objektart (ETC)')].concat(keys.map((k) => F(k, ETC.labels[k.slice(4)] || k.slice(4))));
  }

  // ---------------------------------------------------------------- Messdaten
  function attr(r, k) { const a = (r.attrs || []).find((x) => x[0] === k); return a ? a[a.length - 1] : null; }
  const isRecord = (tag) => ['MEASUREMENT', 'REPORT', 'PARAMETER', 'RESULT'].includes(tag) || tag.startsWith('SEQ');
  const bool = (s) => { const t = (s || '').toLowerCase(); return t === 'true' ? true : t === 'false' ? false : null; };

  const DeviceData = {
    titles: {
      'ZLPE': 'Schleifenimpedanz ZL-PE', 'ZLN-IK': 'Netzinnenimpedanz ZL-N / Ik', 'ZLN': 'Netzinnenimpedanz ZL-N',
      'RISO': 'Isolationswiderstand', 'RLO': 'Niederohmmessung RLO', 'RE': 'Erdungswiderstand RE',
      'IDN-UIDN': 'RCD Berührungsspannung UΔN', 'IDN-ta': 'RCD Auslösezeit tA', 'IF-UIDN': 'RCD Berührungsspannung (Rampe)',
      'IF-ID': 'RCD Auslösestrom IΔ (Rampe)', 'IDN': 'RCD Prüfung IΔN', 'IF': 'RCD Rampe IF',
      'U': 'Spannung', 'ZST': 'Standortisolation', 'ZLN-dU': 'Spannungsfall ΔU', 'IZANGE': 'Zangenstrom',
      'RCM': 'RCM', 'PRCD': 'PRCD', 'IMD': 'Isolationsüberwachung', 'REISO': 'Erdungswiderstand (Iso)',
    },
    parse(s) {
      let t = (s || '').trim(); let prefix = '';
      while (t && '<>=≤≥'.includes(t[0])) { prefix += t[0]; t = t.slice(1); }
      return [prefix, dbl(t.replace(/,/g, '.'))];
    },
    measurements(n) {
      return n.records.filter((r) => r.name === 'MEASUREMENT').map((m) => {
        const type = attr(m, 'type') || attr(m, 'txt') || '?';
        const comp = bool(attr(m, 'completed'));
        return {
          type, date: attr(m, 'testdate') || '', passed: bool(attr(m, 'passed')), completed: comp == null ? true : comp,
          title: DeviceData.titles[type] || type,
          params: (m.children || []).filter((c) => c.name === 'PARAMETER').map((c) => [attr(c, 'selectionlist') || '', attr(c, 'value') || '']),
          results: (m.children || []).filter((c) => c.name === 'RESULT').map((r) => {
            const raw = attr(r, 'value') || '';
            const [p, v] = DeviceData.parse(raw);
            return { variable: attr(r, 'variable') || '', raw, value: v, prefix: p, unit: attr(r, 'unit') || '',
              lower: attr(r, 'lowerlimit') || '', upper: attr(r, 'upperlimit') || '', passed: bool(attr(r, 'passed')) };
          }),
        };
      });
    },
    result(m, v) { return m.results.find((r) => r.variable === v) || null; },
    reports(n) {
      return n.records.filter((r) => r.name === 'REPORT').map((r) => ({ type: attr(r, 'type') || '', text: attr(r, 'txt') || '', date: attr(r, 'testdate') || '', passed: bool(attr(r, 'passed')) }));
    },
    short(v) {
      const a = Math.abs(v);
      const digits = a < 10 ? 3 : (a < 100 ? 2 : 0);
      return new Intl.NumberFormat('de-DE', { maximumFractionDigits: digits, minimumFractionDigits: 0, useGrouping: false }).format(v);
    },
    display(r) {
      if (r.value == null) return r.raw;
      const unit = r.unit === 'Ohm' ? 'Ω' : r.unit;
      const v = r.value, a = Math.abs(v);
      let scaled = v, pre = '';
      if (a === 0) { /* */ } else if (a >= 1e6) { scaled = v / 1e6; pre = 'M'; } else if (a >= 1e3 && unit === 'Ω') { scaled = v / 1e3; pre = 'k'; } else if (a < 1 && unit !== 'Ω') { scaled = v * 1e3; pre = 'm'; }
      return `${r.prefix}${DeviceData.short(scaled)} ${pre}${unit}`;
    },
    limitText(r) {
      const conv = (s) => {
        if (!s) return '';
        const [p, v] = DeviceData.parse(s);
        if (v == null) return s;
        return DeviceData.display({ raw: s, value: v, prefix: p, unit: r.unit });
      };
      return [conv(r.lower), conv(r.upper)].filter((x) => x).join(' … ');
    },
    fillFields(n, overwrite = false) {
      const ms = DeviceData.measurements(n).filter((m) => m.completed);
      if (!ms.length) return;
      const all = (v) => ms.flatMap((m) => m.results.filter((r) => r.variable === v && r.value != null));
      const set = (key, value) => { if (value == null) return; if (overwrite || !n.props[key]) n.props[key] = value; };
      const maxBy = (arr) => arr.reduce((a, b) => (a == null || b.value > a.value ? b : a), null);
      const minBy = (arr) => arr.reduce((a, b) => (a == null || b.value < a.value ? b : a), null);
      const num = (r, scale = 1, digits = 2) => (r && r.value != null ? r.prefix + fmt(r.value * scale, digits) : null);
      if (n.kind === 'stromkreis') {
        set('zs', num(maxBy(all('ZLPE')), 1, 3));
        const ikPE = ms.filter((m) => m.type === 'ZLPE').map((m) => DeviceData.result(m, 'IK')).filter((r) => r && r.value != null);
        set('ik', num(minBy(ikPE), 1, 0));
        set('zln', num(maxBy(all('ZLN')), 1, 3));
        const ikLN = ms.filter((m) => m.type.startsWith('ZLN')).map((m) => DeviceData.result(m, 'IK')).filter((r) => r && r.value != null);
        set('ikln', num(minBy(ikLN), 1, 0));
        set('riso', num(minBy(all('RISO')), 1e-6, 2));
        set('rlo', num(maxBy(all('RLO')), 1, 2));
        set('re', num(maxBy(all('RE')), 1, 2));
        const withU = ms.filter((m) => { const u = DeviceData.result(m, 'ULN'); return u && u.value != null; });
        if (withU.length) set('uln', num(DeviceData.result(withU[withU.length - 1], 'ULN'), 1, 0));
      } else if (n.kind === 'rcd') {
        set('ia', num(maxBy(all('ID')), 1e3, 1));
        set('ta', num(maxBy(all('ta')), 1e3, 0));
        set('ul', num(maxBy(all('UIDN')), 1, 1));
      }
    },
    latestDate(n) {
      const ds = allNodes(n).flatMap((x) => x.records).map((r) => parseDT(attr(r, 'testdate'))).filter(Boolean);
      if (!ds.length) return null;
      return dateDE(new Date(Math.max(...ds.map((d) => d.getTime()))));
    },
    earliestDate(n) {
      const ds = allNodes(n).flatMap((x) => x.records).map((r) => parseDT(attr(r, 'testdate'))).filter(Boolean);
      if (!ds.length) return null;
      return dateDE(new Date(Math.min(...ds.map((d) => d.getTime()))));
    },
  };

  // ---------------------------------------------------------------- Bewertung
  function num(s) {
    if (s == null) return null;
    let t = String(s).replace(/,/g, '.');
    t = t.replace(/^[<>≥≤=\s]+|[<>≥≤=\s]+$/g, '');
    return dbl(t);
  }
  function fmt(v, digits = 2) { return v.toFixed(digits).replace('.', ','); }

  const Status = { ok: 'ok', fail: 'fail', open: 'open' };
  const StatusText = { ok: 'i.O.', fail: 'n.i.O.', open: 'offen' };
  const StatusLabel = { ok: 'in Ordnung', fail: 'Mängel', open: 'nicht geprüft' };
  const C = (label, value, limit, status) => ({ label, value, limit, status });

  const Eval = {
    u0: 230,
    checks(n) { return n.kind === 'stromkreis' ? Eval.circuit(n) : n.kind === 'rcd' ? Eval.rcd(n) : []; },
    statusOf(checks) {
      if (!checks.length) return 'open';
      if (checks.some((c) => c.status === 'fail')) return 'fail';
      if (checks.some((c) => c.status === 'open')) return 'open';
      return 'ok';
    },
    status(n) { return Eval.statusOf(Eval.checks(n)); },
    subtreeStatus(n) {
      const items = allNodes(n).filter((x) => x.kind === 'rcd' || x.kind === 'stromkreis');
      if (!items.length) return 'open';
      const s = items.map(Eval.status);
      if (s.includes('fail')) return 'fail';
      if (s.includes('open')) return 'open';
      return 'ok';
    },
    ioCheck(label, v) {
      if (v === 'i.O.') return C(label, 'i.O.', 'ohne Mängel', 'ok');
      if (v === 'n.i.O.') return C(label, 'n.i.O.', 'ohne Mängel', 'fail');
      return C(label, '—', 'ohne Mängel', 'open');
    },
    tripFactor(ch) {
      switch (ch) {
        case 'B': case 'B/L': case 'L': return 5;
        case 'C': case 'C/G': case 'G': return 10;
        case 'D': return 20; case 'K': return 14; case 'Z': return 3;
        default: return null;
      }
    },
    circuit(n) {
      const p = n.props, c = [];
      c.push(Eval.ioCheck('Besichtigung', p.sicht));
      const rlo = num(p.rlo);
      c.push(rlo != null ? C('Schutzleiterwiderstand RLO', `${fmt(rlo)} Ω`, '≤ 1,00 Ω (Richtwert)', rlo <= 1 ? 'ok' : 'fail')
        : C('Schutzleiterwiderstand RLO', '—', '≤ 1,00 Ω (Richtwert)', 'open'));
      const riso = num(p.riso);
      if (riso != null) {
        const shown = (p.riso || '').includes('>') ? `> ${fmt(riso, 0)}` : fmt(riso);
        c.push(C('Isolationswiderstand RISO', `${shown} MΩ`, '≥ 1,00 MΩ (500 V DC)', riso >= 1 ? 'ok' : 'fail'));
      } else c.push(C('Isolationswiderstand RISO', '—', '≥ 1,00 MΩ (500 V DC)', 'open'));
      const zs = num(p.zs);
      let ik = num(p.ik); if (ik == null && zs != null && zs > 0) ik = Eval.u0 / zs;
      const k = Eval.tripFactor(p.char), inn = num(p.inenn);
      const lim = Eval.deviceIkLimit(n);
      if (k != null && inn != null) {
        const ia = k * inn;
        const limit = `Ik ≥ ${fmt(ia, 0)} A  (Zs ≤ ${fmt(Eval.u0 / ia)} Ω)`;
        if (ik != null) {
          let v = `Ik = ${fmt(ik, 0)} A`; if (zs != null) v += `, Zs = ${fmt(zs)} Ω`;
          c.push(C(`Abschaltbedingung (${p.char || ''}${p.inenn || ''})`, v, limit, ik >= ia ? 'ok' : 'fail'));
        } else c.push(C('Abschaltbedingung', '—', limit, 'open'));
      } else if (lim != null && ik != null) {
        c.push(C(`Abschaltbedingung (${p.char || ''}${p.inenn || ''})`, `Ik = ${fmt(ik, 0)} A`, `Ik ≥ ${fmt(lim, 0)} A (Grenzwert Prüfgerät)`, ik >= lim ? 'ok' : 'fail'));
      } else c.push(C('Abschaltbedingung', '—', 'Charakteristik und Nennstrom angeben', 'open'));
      c.push(Eval.ioCheck('Erprobung', p.erprobung));
      if (p.drehfeld === 'rechts' || p.drehfeld === 'links') c.push(C('Drehfeld', p.drehfeld, 'rechts', p.drehfeld === 'rechts' ? 'ok' : 'fail'));
      const d = Eval.deviceCheck(n); if (d) c.push(d);
      return c;
    },
    deviceIkLimit(n) {
      const l = DeviceData.measurements(n).map((m) => DeviceData.result(m, 'IK')).filter(Boolean).map((r) => DeviceData.parse(r.lower)[1]).filter((x) => x != null);
      return l.length ? Math.max(...l) : null;
    },
    deviceCheck(n) {
      const ms = DeviceData.measurements(n);
      if (!ms.length) return null;
      const failed = ms.filter((m) => m.passed === false);
      if (!failed.length) return C('Bewertung Prüfgerät', `${ms.length} Messung(en) bestanden`, 'Grenzwerte des Geräts', 'ok');
      const text = failed.map((m) => {
        const bad = m.results.filter((r) => r.passed === false).map((r) => `${r.variable} ${DeviceData.display(r)}`);
        return bad.length ? `${m.title} (${bad.join(', ')})` : m.title;
      }).join('; ');
      return C('Bewertung Prüfgerät', 'nicht bestanden: ' + text, 'Grenzwerte des Geräts', 'fail');
    },
    rcd(n) {
      const p = n.props, c = [];
      const idn = num(p.idn);
      const selective = (p.typ || '').endsWith('S') || (p.art || '').includes('Selektiv') || p.art === 'SRCD';
      const maxT = selective ? 500 : 300;
      const ia = num(p.ia);
      if (idn != null && ia != null) c.push(C('Auslösestrom IΔ', `${fmt(ia, 1)} mA`, `${fmt(idn * 0.5, 1)} … ${fmt(idn, 0)} mA`, ia >= idn * 0.5 && ia <= idn ? 'ok' : 'fail'));
      else c.push(C('Auslösestrom IΔ', '—', '0,5 … 1 × IΔN', 'open'));
      const ta = num(p.ta);
      c.push(ta != null ? C('Auslösezeit tA (bei IΔN)', `${fmt(ta, 1)} ms`, `≤ ${fmt(maxT, 0)} ms`, ta <= maxT ? 'ok' : 'fail')
        : C('Auslösezeit tA (bei IΔN)', '—', `≤ ${fmt(maxT, 0)} ms`, 'open'));
      const ul = num(p.ul);
      c.push(ul != null ? C('Berührungsspannung UΔN', `${fmt(ul, 1)} V`, '≤ 50 V', ul <= 50 ? 'ok' : 'fail')
        : C('Berührungsspannung UΔN', '—', '≤ 50 V', 'open'));
      c.push(Eval.ioCheck('Prüftaste', p.taste));
      const d = Eval.deviceCheck(n); if (d) c.push(d);
      return c;
    },
  };

  // ---------------------------------------------------------------- Checklisten
  const Checklist = {
    lists: ['besichtigung', 'erprobung', 'protokollierung'],
    title: { besichtigung: 'Besichtigung', erprobung: 'Erprobung', protokollierung: 'Protokollierung' },
    items: {
      besichtigung: ['Schutz gegen direktes Berühren', 'Brandschottung', 'Leiter (Strombelastbarkeit / Spannungsfall)',
        'Zugänglichkeit', 'Zusätzlicher (örtlicher) Potentialausgleich', 'Wärmeerzeugende Betriebsmittel',
        'Betriebsmittel', 'Auswahl Betriebsmittel (äußere Einflüsse)', 'Kennzeichnung Stromkreise',
        'Kennzeichnung Sicherungen', 'Kennzeichnung Schalter', 'Kennzeichnung Klemmen / Leiterverbindungen',
        'Kennzeichnung N- und PE-Leiter', 'Schutz und Überwachungseinheiten',
        'Querschnitt der Schutz- / Erdungs- / PA-Leiter', 'Sicherheitseinrichtungen',
        'Trenn- und Schalteinrichtungen', 'Vollständige Dokumentation', 'Schutzisolierung', 'Schutztrennung',
        'Kleinspannung mit sicherer Trennung', 'Gebäudesystemtechnik - Anordnung Buskomponente',
        'Gebäudesystemtechnik - Leitungsverlegung', 'Gebäudesystemtechnik - Leitungslängen',
        'Gebäudesystemtechnik - Zielbezeichnung'],
      erprobung: ['Funktionsprüfung der elektrischen Anlage', 'Rechtsdrehfeld der Steckdosen', 'Spannungsfestigkeit',
        'Spannungspolarität', 'Drehrichtung der Motoren', 'Funktionsprüfung der Gebäudesystemtechnik',
        'Funktion RCD Schutzschalter', 'Zähleranlauf'],
      protokollierung: ['Schaltungsunterlagen übergeben', 'EIB-Lastenheft und Dokumentation übergeben',
        'Prüfergebnis mängelfrei', 'Prüfplakette im Stromkreisverteiler eingeklebt',
        'Anlage entspricht den anerkannten Regeln der Elektrotechnik'],
    },
    choices(list) { return list === 'protokollierung' ? ['ja', 'nein'] : ['i.O.', 'n.i.O.', 'entfällt']; },
    key(list, item) { return `chk.${list}|${item}`; },
  };

  // ---------------------------------------------------------------- Bemerkungen / Bilder
  const Remarks = {
    parse(s) { if (!s) return []; try { const r = JSON.parse(s); return Array.isArray(r) ? r : []; } catch (e) { return []; } },
    list(n) { return Remarks.parse(n.props.bemerkungen); },
    encode(r) {
      if (!r.length) return null;
      return JSON.stringify(r.map((x) => ({ id: x.id || uuid(), title: x.title || '', text: x.text || '', image: x.image || '' })));
    },
    make(title = '', text = '', image = '') { return { id: uuid(), title, text, image }; },
  };

  // ---------------------------------------------------------------- Messwerttabelle (ETC)
  function etcValue(raw, unit) {
    let t = raw.trim(), cmp = '';
    while (t && '<>='.includes(t[0])) { cmp += t[0]; t = t.slice(1); }
    const parts = t.toUpperCase().split('E').filter((x) => x !== '');
    if (parts.length !== 2 || !/^[+-]?\d+$/.test(parts[1])) return raw + (unit ? ' ' + unit : '');
    const exp = parseInt(parts[1], 10);
    const pre = { '-9': 'n', '-6': 'µ', '-3': 'm', '0': '', '3': 'k', '6': 'M', '9': 'G' }[String(exp)];
    if (pre == null) {
      const v = (dbl(parts[0]) || 0) * Math.pow(10, exp);
      return cmp + DeviceData.short(v) + ' ' + unit;
    }
    return cmp + parts[0].replace(/\./g, ',') + ' ' + pre + unit;
  }

  function measurementRows(customer, variant = 'betriebsmittel') {
    const rows = [];
    const worst = (n, type, v, max) => {
      const all = DeviceData.measurements(n).filter((m) => type(m.type)).flatMap((m) => m.results.filter((r) => r.variable === v && r.value != null));
      if (!all.length) return null;
      return all.reduce((a, b) => (max ? (b.value > a.value ? b : a) : (b.value < a.value ? b : a)));
    };
    const pair = (a, b) => [a && etcValue(a.raw, a.unit), b && etcValue(b.raw, b.unit)].filter((x) => x).join(' / ');
    const manual = (v, unit) => {
      if (v == null) return '';
      let t = String(v).trim(); if (!t) return '';
      let cmp = '';
      while (t && '<>='.includes(t[0])) { cmp += t[0]; t = t.slice(1); }
      t = t.trim();
      const x = dbl(t.replace(/,/g, '.'));
      if (x == null) return `${v} ${unit}`;
      let val = x, u = unit;
      if (unit === 'Ohm' && x > 0 && x < 1) { val = x * 1000; u = 'mOhm'; }
      else if (unit === 'A' && x >= 1000) { val = x / 1000; u = 'kA'; }
      else if (unit === 'MOhm' && x > 0 && x < 1) { val = x * 1000; u = 'kOhm'; }
      let s = val.toFixed(2).replace('.', ',');
      while (s.includes(',') && s.endsWith('0')) s = s.slice(0, -1);
      if (s.endsWith(',')) s = s.slice(0, -1);
      return (cmp ? cmp + ' ' : '') + s + ' ' + u;
    };
    const passText = (n) => {
      const ms = DeviceData.measurements(n);
      if (ms.length) return ms.some((m) => m.passed === false) ? 'Nein' : 'Ja';
      const done = Eval.checks(n).filter((c) => c.status !== 'open');
      if (done.some((c) => c.status === 'fail')) return 'Nein';
      return done.length ? 'Ja' : '';
    };
    const circuitRow = (n) => {
      const p = n.props;
      let zs = pair(worst(n, (t) => t === 'ZLPE', 'ZLPE', true), worst(n, (t) => t === 'ZLPE', 'IK', false));
      if (!zs) zs = [manual(p.zs, 'Ohm'), manual(p.ik, 'A')].filter((x) => x).join(' / ');
      let zi = pair(worst(n, (t) => t.startsWith('ZLN'), 'ZLN', true), worst(n, (t) => t.startsWith('ZLN'), 'IK', false));
      if (!zi) zi = [manual(p.zln, 'Ohm'), manual(p.ikln, 'A')].filter((x) => x).join(' / ');
      const wr = worst(n, (t) => t === 'RISO', 'RISO', false);
      const riso = wr ? etcValue(wr.raw, wr.unit) : manual(p.riso, 'MOhm');
      const wl = worst(n, (t) => t === 'RLO', 'RLO', true);
      const rlo = wl ? etcValue(wl.raw, wl.unit) : manual(p.rlo, 'Ohm');
      let q = (p.querschnitt || '').replace(/,/g, '.');
      if (p.pe) q += ' / PE ' + p.pe.replace(/,/g, '.');
      const pt = passText(n);
      return { cells: [p.nr || '', n.name, p.leitung || '', p.adern || '', q, p.char || '', p.inenn ? p.inenn + 'A' : '', zs, zi, riso, '', '', '', '', '', rlo, pt], bold: false, passed: pt };
    };
    const rcdRow = (n) => {
      const p = n.props;
      const a = worst(n, (t) => t.startsWith('IF'), 'ID', true), b = worst(n, (t) => t === 'IDN-ta', 'ta', true), c = worst(n, (t) => t.endsWith('UIDN'), 'UIDN', true);
      const id = a ? etcValue(a.raw, a.unit) : manual(p.ia, 'mA');
      const ta = b ? etcValue(b.raw, b.unit) : manual(p.ta, 'ms');
      const ub = c ? etcValue(c.raw, c.unit) : manual(p.ul, 'V');
      const pt = passText(n);
      return { cells: ['', n.name, '', '', '', '', '', '', '', '', p.inenn ? p.inenn + 'A' : '', p.idn ? p.idn + 'mA' : '', id, ta, ub, '', pt], bold: true, passed: pt };
    };
    const walk = (n) => {
      switch (n.kind) {
        case 'verteiler':
          rows.push({ cells: ['', n.name].concat(Array(15).fill('')), bold: true, passed: '' });
          n.children.forEach(walk); break;
        case 'rcd': rows.push(rcdRow(n)); n.children.forEach(walk); break;
        case 'stromkreis':
          rows.push(circuitRow(n));
          // Zuleitung als Verteiler (wie im PROFITEST möglich): FI und Stromkreise darunter mit aufführen
          if (isContainer(n)) n.children.filter((x) => x.kind === 'rcd' || x.kind === 'stromkreis').forEach(walk);
          if (variant === 'betriebsmittel') {
            for (const b of n.children.filter((x) => x.kind === 'betriebsmittel')) {
              const p = b.props;
              const q = (p.querschnitt || '').replace(/,/g, '.');
              const name = [b.name, p.typ || '', p.ort || ''].filter((x) => x).join(' – ');
              rows.push({ cells: ['', name, p.leitung || '', p.adern || '', q].concat(Array(12).fill('')), bold: true, passed: '' });
            }
          }
          break;
        default: n.children.forEach(walk);
      }
    };
    walk(customer);
    return rows;
  }

  // ---------------------------------------------------------------- Verteiler Prüfung
  const I = (key, lines, o = {}) => ({ key, lines, nv: !!o.nv, kind: o.kind || 'check', unitV: o.unit,
    get title() { return this.lines.join(' '); },
    get unit() { return this.kind === 'check' ? null : this.kind === 'temperature' ? '°C' : this.unitV; } });
  const VP = {
    sections: [
      { number: 1, title: 'Raum und Umfeld', items: [I('zugang', ['Zugänglichkeit']), I('sauber', ['Sauberkeit des Raumes']),
        I('sibel', ['Sicherheitsbeleuchtung'], { nv: true }), I('lueftung', ['Raumbelüftung']), I('brand', ['Brandschutz']),
        I('pa', ['Potentialausgleich', 'z.B. Kabelbahn, Boden'], { nv: true })] },
      { number: 2, title: 'Dokumentation', items: [I('plaene', ['Stromlaufpläne vollständig']), I('legende', ['Legende']),
        I('rcdtest', ['RCD Prüfung halbjährlich', 'Test durchgeführt'])] },
      { number: 3, title: 'Verteilung', items: [I('bedienertiefe', ['Bedien- und Gangbreite', '(VDE 0100-729, min. 0,7 m)']),
        I('beruehrschutz', ['Berührungsschutz']), I('beschriftung', ['Beschriftungen']), I('selektiv', ['Selektivität gegeben']),
        I('nenngroessen', ['Nenngrößen der Sicherungen', 'zum Querschnitte']), I('trennklemmen', ['Trennklemmen'], { nv: true }),
        I('npe', ['Zuordenbarkeit N-, PE-Leiter']), I('einfuehrung', ['Leitungseinführungen']), I('zugentlast_v', ['Zugentlastungen']),
        I('tempvert', ['Temperaturprüfungen'], { kind: 'temperature' }), I('ueberspannung', ['Blitz- Überspannungsschutz']),
        I('reserve', ['Platzreserve']), I('schuetze', ['Abstand von Schützen', 'zur Wärmeableitung'])] },
      { number: 4, title: 'Kabel und Leitungen', items: [I('querschnitte', ['Querschnitte, Bauart']), I('verlegung', ['Verlegung, Klemmstellen,', 'Dosen']),
        I('befestigung', ['Befestigung']), I('zugentlast_k', ['Zugentlastungen']), I('funktionserhalt', ['Funktionserhalt']),
        I('tempkabel', ['Temperatur', 'z.B. bei Kabelhäufungen'], { kind: 'temperature' })] },
      { number: 5, title: 'Sonstige Betriebsmittel / Räume', items: [I('loescher', ['Feuerlöscher'], { nv: true }),
        I('brandtueren', ['Brandschutztüren (Keile usw.)'], { nv: true }), I('schalter', ['Schalter, Steckdosen,', 'Leuchten'], { nv: true })] },
      { number: 6, title: 'Erproben', items: [I('rcdtaste', ['RCD-Prüftaste betätigt'], { nv: true }), I('schaltgeraete', ['Schalt- und', 'Schutzeinrichtungen']),
        I('notaus', ['Not-Aus / Not-Halt'], { nv: true }), I('verriegelung', ['Verriegelungen'], { nv: true }),
        I('meldung', ['Melde- und', 'Anzeigeeinrichtungen'], { nv: true }), I('drehfeld', ['Drehfeld rechts'], { nv: true })] },
      { number: 7, title: 'Messungen am Verteiler', items: [I('u_ln', ['Spannung L-N'], { kind: 'value', unit: 'V' }),
        I('u_ll', ['Spannung L-L'], { nv: true, kind: 'value', unit: 'V' }), I('polaritaet', ['Polarität, Anschluss', 'N- und PE-Leiter']),
        I('pa_durchg', ['Durchgängigkeit', 'Schutzpotentialausgleich'], { kind: 'value', unit: 'Ω' })] },
    ],
    get items() { return VP.sections.flatMap((s) => s.items); },
    key(k) { return 'vp.' + k; },
    suggestions(v, customer) {
      const c = customer ? customer.props : {};
      const zul = v.kind === 'stromkreis' ? v : v.children.find((x) => x.kind === 'stromkreis' && x.name.toLowerCase().startsWith('zuleitung'));
      const zp = zul ? zul.props : {};
      let leitung = [zp.leitung || '', [zp.adern, zp.querschnitt].filter((x) => x != null && x !== '').join('x')].filter((x) => x).join(' ');
      if (zp.querschnitt) leitung += 'mm²';
      if (zp.pe) leitung += ` / PE ${zp.pe}mm²`;
      const sich = [zp.char || '', zp.inenn ? `${zp.inenn} A` : ''].filter((x) => x).join(' ');
      const objekt = [customer ? customer.name : '', c.adresse || '', [c.plz, c.ort].filter((x) => x != null && x !== '').join(' ')].filter((x) => x).join('\n');
      const uv = [v.name, v.props.ort || ''].filter((x) => x).join(' ');
      let erdung = '';
      if (zp.re != null) { const d = dbl(zp.re.replace(/,/g, '.')); if (d != null) erdung = (d * 1000).toFixed(0); }
      const neu = (c.pruefgrund || '').toLowerCase().startsWith('neu');
      const u = c.spannung || '';
      return {
        objekt, uv, abs_leitung: leitung, abs_sicherung: sich,
        datum: c.datum != null ? c.datum : '', pruefer: c.pruefer != null ? c.pruefer : (S('an.pruefer') || ''),
        zaehler_nr: c.zaehlernr != null ? c.zaehlernr : '', zaehler_stand: c.zaehlerstand != null ? c.zaehlerstand : '',
        erdung, art: neu ? 'erst' : 'wiederholung', anlass: neu ? 'Erstprüfung' : 'Wiederholungsprüfung',
        netz: c.netz != null ? c.netz : 'TN-C-S', spannung: (!u || u === '230') ? '230/400 V' : u + ' V',
        auftraggeber: customer ? customer.name : '', betreiber: customer ? customer.name : '',
        geraet: nonEmpty(c.messgeraet) || S('an.messgeraet') || '',
        kalibrierung: c.kalibrierung != null ? c.kalibrierung : '',
        frist: '48', erdung_einheit: 'mΩ',
      };
    },
    value(v, k, customer) {
      if (has(v.props, VP.key(k))) return v.props[VP.key(k)];
      if (k === 'naechste') return VP.nextDate(VP.value(v, 'datum', customer), parseInt(VP.value(v, 'frist', customer), 10) || 48);
      const s = VP.suggestions(v, customer)[k];
      return s == null ? '' : s;
    },
    nextDate(datum, months) {
      const d = parseD(datum); if (!d) return '';
      const n = new Date(d.getFullYear(), d.getMonth() + months, 1);
      // Calendar: Tag beibehalten bzw. auf Monatsende kürzen
      const last = new Date(n.getFullYear(), n.getMonth() + 1, 0).getDate();
      n.setDate(Math.min(d.getDate(), last));
      return `${pad(n.getMonth() + 1, 2)}/${n.getFullYear()}`;
    },
    anlaesse: ['Erstprüfung', 'Wiederholungsprüfung', 'Erweiterung', 'Änderung', 'Instandsetzung'],
    netzformen: ['TN-C', 'TN-S', 'TN-C-S', 'TT', 'IT'],
    fristen: ['6', '12', '24', '36', '48'],
    defects(v) {
      const r = [];
      for (const sec of VP.sections) for (const it of sec.items) {
        if (v.props[VP.key(it.key)] !== 'n.i.O.') continue;
        const bem = v.props[VP.key(it.key + '.bem')] || '';
        const wv = v.props[VP.key(it.key + '.wert')];
        const w = wv != null ? `${wv} ${it.unit || ''}` : '';
        r.push({ id: it.key, title: `${sec.number}. ${it.title}`, detail: [bem, w].filter((x) => x).join(' '),
          refs: VP.photoRefs(v, it.key), defaultMeasure: 'Mangel beseitigen, Instandsetzung durch Elektrofachkraft' });
      }
      for (const row of measurementRows(v, 'stromkreis')) {
        if (row.bold || row.passed !== 'Nein') continue;
        const c = row.cells, d = [];
        if (c[9]) d.push('RISO ' + c[9]);
        if (c[7]) d.push('Zs ' + c[7]);
        if (c[15]) d.push('RLO ' + c[15]);
        r.push({ id: 'sk.' + c[1], title: 'Stromkreis ' + c[1], detail: d.join(', '), refs: '',
          defaultMeasure: c[9] ? 'Isolationsfehler suchen und beheben, Messung wiederholen' : 'Ursache prüfen und beheben, Messung wiederholen' });
      }
      for (const n of allNodes(v)) {
        if (n.kind === 'rcd' && Eval.checks(n).some((c) => c.status === 'fail'))
          r.push({ id: 'rcd.' + n.name, title: 'RCD ' + n.name, detail: 'Auslösewerte nicht eingehalten', refs: '', defaultMeasure: 'RCD austauschen, Messung wiederholen' });
      }
      return r;
    },
    stufe(v, d) { const s = v.props[VP.key(d.id + '.stufe')]; return s != null ? s : 'M'; },
    measure(v, d) { const m = v.props[VP.key(d.id + '.massnahme')] || ''; return m || d.defaultMeasure; },
    rcds(v) {
      return allNodes(v).filter((n) => n.kind === 'rcd').map((n) => {
        const p = n.props; const u = (k, unit) => (p[k] ? `${p[k]} ${unit}` : '–');
        return [n.name, p.typ ? p.typ : '–', u('inenn', 'A'), u('idn', 'mA'), u('ia', 'mA'), u('ta', 'ms'), u('ul', 'V')];
      });
    },
    photos(v) { return Remarks.parse(v.props[VP.key('bilder')]); },
    photoRefs(v, item) { return VP.photos(v).map((b, i) => [b, i]).filter(([b]) => b.title === item).map(([, i]) => 'B' + (i + 1)).join(', '); },
    photoCaption(r) {
      const it = VP.items.find((x) => x.key === r.title);
      return [it ? it.title : '', r.text].filter((x) => x).join(' – ');
    },
    result(v) {
      const r = v.props[VP.key('ergebnis')]; if (r) return r;
      return VP.items.some((it) => v.props[VP.key(it.key)] === 'n.i.O.') ? 'nio' : 'io';
    },
  };

  // ---------------------------------------------------------------- CSV
  function csv(customer, kindName, ident) {
    const q = (s) => (/[;"\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s);
    const lines = [['Pfad', 'Objektart', 'Identnummer', 'Bezeichnung', 'Nr.', 'Leitungsart', 'Leiteranzahl', 'Querschnitt',
      'Charakteristik', 'Nennstrom', 'Zs [Ω]', 'Ik L-PE [A]', 'ZL-N [Ω]', 'Ik L-N [A]', 'RISO [MΩ]', 'RLO [Ω]',
      'RE [Ω]', 'RCD Typ', 'IΔN [mA]', 'IΔ [mA]', 'tA [ms]', 'UΔN [V]', 'Besichtigung', 'Erprobung', 'Bewertung', 'Bemerkung'].join(';')];
    const walk = (n, path) => {
      const p = n.props, g = (k) => p[k] || '';
      const status = (n.kind === 'stromkreis' || n.kind === 'rcd') ? StatusText[Eval.status(n)] : '';
      lines.push([path.join(' › '), kindName(n), ident(n), n.name, g('nr'), g('leitung'), g('adern'), g('querschnitt'), g('char'), g('inenn'),
        g('zs'), g('ik'), g('zln'), g('ikln'), g('riso'), g('rlo'), g('re'), n.kind === 'rcd' ? g('typ') : '', g('idn'), g('ia'), g('ta'),
        g('ul'), g('sicht'), g('erprobung'), status, g('bemerkung')].map(q).join(';'));
      for (const c of n.children) walk(c, path.concat([n.name]));
    };
    walk(customer, []);
    return '﻿' + lines.join('\r\n');
  }
  function kindName(n) { return ETC.tagTitles[n.props['etc.tag'] || ''] || KindTitle[n.kind]; }
  function ident(n) {
    if (n.props['etc.id']) return n.props['etc.id'];
    return (ETC.idPrefix[ETC.tag(n)] || 'X') + pad(parseInt(n.props.ident, 10) || 0, 7);
  }

  return {
    settings, S, uuid, dateDE, stamp, parseD, pad, dbl, has,
    Catalog, KINDS, KindTitle, ChildKinds, fields, defaults, measurementKeys, maengel, standorte, sllValues,
    makeNode, normalizeNode, allNodes, isContainer, reIdentified, renumber, find, pathTo, clone, Store, filterTree,
    ETC, dynamicFields, attr, isRecord, DeviceData, num, fmt, Status, StatusText, StatusLabel, Eval, Checklist, Remarks,
    etcValue, measurementRows, VP, csv, kindName, ident,
  };
});
