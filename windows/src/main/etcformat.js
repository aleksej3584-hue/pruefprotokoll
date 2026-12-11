// ETC-Strukturdateien (.etc / Gerätedaten-XML) lesen und schreiben (ETCFormat.swift)
const fs = require('fs');
const path = require('path');
const { DOMImplementation } = require('@xmldom/xmldom');
const X = require('./xml');
const Core = require('../shared/core');
const { ETC, DeviceData, makeNode, defaults, isRecord, pad, stamp } = Core;

function rawFromEl(e) { return { name: e.nodeName, attrs: X.attrs(e), children: X.kids(e).map(rawFromEl) }; }
function elFromRaw(doc, r) {
  const e = doc.createElement(r.name);
  for (const a of r.attrs || []) if (a.length === 2) e.setAttribute(a[0], a[1]);
  for (const c of r.children || []) e.appendChild(elFromRaw(doc, c));
  return e;
}

const encodePairs = (p) => JSON.stringify(p.map(([a, b]) => [a, b]));
function decodePairs(s) { try { const a = JSON.parse(s); return a.filter((x) => x.length === 2).map((x) => [x[0], x[1]]); } catch (e) { return []; } }

function nodeFrom(e) {
  const tag = e.nodeName || 'DEFINABLE';
  const kind = ETC.kindForTag(tag);
  const n = makeNode(kind, X.attr(e, 'txt') != null ? X.attr(e, 'txt') : tag);
  n.props['etc.tag'] = tag;
  const order = [];
  for (const [k, v] of X.attrs(e)) { order.push(k); n.props['etc.' + k] = v; }
  n.props['etc.order'] = order.join(',');
  for (const m of ETC.maps(kind)) {
    let v = X.attr(e, m.attr);
    if (v == null && ETC.alternates[m.attr]) v = X.attr(e, ETC.alternates[m.attr]);
    if (v != null) n.props[m.key] = ETC.fromFile(v, m);
  }
  if (kind === 'kunde') n.props.ansprechpartner = `${X.attr(e, 'firstname') || ''} ${X.attr(e, 'lastname') || ''}`.trim();
  if (kind === 'stromkreis') { const d = X.attr(e, 'dbno'); if (d != null) n.props.nr = d; else delete n.props.nr; }
  for (const c of X.kids(e)) {
    if (isRecord(c.nodeName)) n.records.push(rawFromEl(c)); else n.children.push(nodeFrom(c));
  }
  DeviceData.fillFields(n);
  return n;
}

function read(file) {
  const doc = X.parseFile(file);
  const root = doc.documentElement;
  const db = X.el(root, 'DATABASE');
  if (!db) throw new Error('Keine DATABASE in der Datei gefunden – ist das eine ETC-Strukturdatei?');
  const elems = X.kids(root);
  const dbIndex = elems.indexOf(db);
  const header = elems.slice(0, dbIndex).map(X.oneLine).join('\n');
  const footer = elems.slice(dbIndex + 1).map(X.oneLine).join('\n');
  const rootAttrs = X.attrs(root), dbAttrs = X.attrs(db);
  const tdev = X.el(root, 'TESTDEVICE');
  const device = (tdev && X.attr(tdev, 'type')) || root.nodeName || 'ETC';
  const dev = (k) => (tdev && X.attr(tdev, k)) || '';

  const nodes = [], loose = [];
  for (const e of X.kids(db)) {
    if (isRecord(e.nodeName)) continue;
    const n = nodeFrom(e);
    if (n.kind === 'kunde') nodes.push(n); else loose.push(n);
  }
  if (loose.length) {
    const k = makeNode('kunde', '', defaults('kunde'), loose);
    k.props['etc.synthetic'] = '1';
    const base = path.basename(file).replace(/\.[^.]*$/, '');
    k.name = loose.length === 1 ? loose[0].name : 'Import ' + base;
    nodes.push(k);
  }
  for (const n of nodes) {
    n.props['etc.root'] = root.nodeName || '';
    n.props['etc.rootattrs'] = encodePairs(rootAttrs);
    n.props['etc.header'] = header;
    n.props['etc.dbattrs'] = encodePairs(dbAttrs);
    n.props['etc.footer'] = footer;
    if (tdev) {
      n.props.messgeraet = `${dev('type')} / Serien-Nr. ${dev('serialno')} (FW ${dev('firmware')})`;
      if (dev('recalibdate')) n.props.kalibrierung = ETC.germanDate(dev('recalibdate'));
    }
    if (!n.props.protokollnr) n.props.protokollnr = stamp();
    const d = DeviceData.latestDate(n);
    if (d) { n.props.datum = d; n.props.ende = d; n.props.beginn = DeviceData.earliestDate(n) || d; }
    if (n.props['etc.synthetic'] === '1') {
      const serial = dev('serialno');
      n.name = 'Gerätedaten' + (serial ? ' ' + serial : '') + (n.props.ende != null ? ' vom ' + n.props.ende : '');
    }
  }
  return { nodes, device };
}

function newDoc(rootName) { return new DOMImplementation().createDocument(null, rootName, null); }

function maxDbno(nodes, acc) {
  for (const n of nodes) {
    const d = parseInt(n.props['etc.dbno'], 10);
    if (!isNaN(d)) { const t = ETC.tag(n); acc[t] = Math.max(acc[t] || 0, d); }
    maxDbno(n.children, acc);
  }
}

function element(doc, n, tag, dbno) {
  const a = {};
  for (const k of Object.keys(n.props)) {
    if (!k.startsWith('etc.')) continue;
    const name = k.slice(4);
    if (['tag', 'order', 'root', 'rootattrs', 'header', 'dbattrs', 'footer', 'synthetic'].includes(name)) continue;
    a[name] = n.props[k];
  }
  const original = (n.props['etc.order'] || '').split(',').filter((x) => x);
  if (!original.length || original.includes('dbno')) a.dbno = String(dbno);
  if (!a.id) {
    let ident = parseInt(n.props.ident, 10); if (isNaN(ident)) ident = dbno;
    a.id = (ETC.idPrefix[tag] || 'X') + pad(ident, 7);
  }
  a.txt = n.name;
  for (const m of ETC.maps(n.kind)) {
    let name = m.attr;
    if (a[name] == null && ETC.alternates[name] && a[ETC.alternates[name]] != null) name = ETC.alternates[name];
    const ours = ETC.toFile(n.props[m.key] || '', m);
    const theirs = a[name] || '';
    if (ETC.fromFile(theirs, m) !== (n.props[m.key] || '')) a[name] = ours;
  }
  if (n.kind === 'kunde') {
    const combined = `${a.firstname || ''} ${a.lastname || ''}`.trim();
    const ap = n.props.ansprechpartner || '';
    if (ap !== combined) { a.firstname = ''; a.lastname = ap; }
  }
  let order = ['dbno', 'id', 'txt'].concat(original.filter((x) => !['dbno', 'id', 'txt'].includes(x)));
  order = order.concat(Object.keys(a).filter((k) => !order.includes(k)).sort());
  const e = doc.createElement(tag);
  for (const k of order) if (a[k] != null) e.setAttribute(k, a[k]);
  return e;
}

function appendChildren(doc, nodes, parent, maxNo, includeRecords = true) {
  for (const n of nodes) {
    const tag = ETC.tag(n);
    let no = parseInt(n.props['etc.dbno'], 10);
    if (isNaN(no)) { no = (maxNo[tag] || 0) + 1; maxNo[tag] = no; }
    const e = element(doc, n, tag, no);
    if (includeRecords) for (const r of n.records) e.appendChild(elFromRaw(doc, r));
    parent.appendChild(e);
    appendChildren(doc, n.children, e, maxNo, includeRecords);
  }
}

function databaseElement(doc, customers, attrs, includeRecords) {
  const db = doc.createElement('DATABASE');
  for (const [k, v] of attrs) db.setAttribute(k, v);
  const top = customers.flatMap((c) => (c.props['etc.synthetic'] === '1' ? c.children : [c]));
  const maxNo = {}; maxDbno(top, maxNo);
  appendChildren(doc, top, db, maxNo, includeRecords);
  return db;
}

function isoNow() {
  const d = new Date(), p = (n) => String(n).padStart(2, '0');
  const off = -d.getTimezoneOffset(), s = off >= 0 ? '+' : '-';
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}${s}${p(Math.floor(Math.abs(off) / 60))}:${p(Math.abs(off) % 60)}`;
}

function write(customers, file) {
  const first = customers[0];
  const rootName = (first && first.props['etc.root']) || 'PROFITEST_M';
  const doc = newDoc(rootName);
  const root = doc.documentElement;
  let rootAttrs = decodePairs((first && first.props['etc.rootattrs']) || '');
  if (!first || first.props['etc.root'] == null) rootAttrs = [['version', '01.05.00'], ['date', isoNow()], ['language', 'ger'], ['country', 'DE']];
  for (const [k, v] of rootAttrs) root.setAttribute(k, v);
  const addRaw = (raw) => {
    if (!raw) return;
    try {
      const w = X.parseString('<h>' + raw + '</h>').documentElement;
      for (const c of X.kids(w)) root.appendChild(doc.importNode(c, true));
    } catch (e) { /* ungültige Kopfdaten weglassen */ }
  };
  addRaw(first && first.props['etc.header']);
  const dbAttrs = first && first.props['etc.dbattrs'] != null ? decodePairs(first.props['etc.dbattrs'])
    : ['version', 'level', 'size', 'language', 'country'].map((k) => [k, '']);
  root.appendChild(databaseElement(doc, customers, dbAttrs, true));
  addRaw(first && first.props['etc.footer']);
  const text = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n' + X.serialize(root, 0, 'pretty', '\r\n');
  fs.writeFileSync(file, Buffer.concat([Buffer.from([0xEF, 0xBB, 0xBF]), Buffer.from(text, 'utf8')]));
}

module.exports = { read, write, databaseElement, newDoc, rawFromEl, elFromRaw };
