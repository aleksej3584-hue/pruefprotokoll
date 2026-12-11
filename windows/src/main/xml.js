// Kleine XML-Hilfen (xmldom): Lesen mit Zeichensatzerkennung, Zugriff, Ausgabe
const fs = require('fs');
const iconv = require('iconv-lite');
const { DOMParser } = require('@xmldom/xmldom');

/// Bytes → Text (BOM oder encoding="…" aus der XML-Deklaration, wie Foundation XMLDocument)
function decode(buf) {
  if (buf[0] === 0xEF && buf[1] === 0xBB && buf[2] === 0xBF) return buf.slice(3).toString('utf8');
  if (buf[0] === 0xFF && buf[1] === 0xFE) return iconv.decode(buf.slice(2), 'utf16le');
  if (buf[0] === 0xFE && buf[1] === 0xFF) return iconv.decode(buf.slice(2), 'utf16be');
  const head = buf.slice(0, 200).toString('latin1');
  const m = /encoding\s*=\s*["']([^"']+)["']/i.exec(head);
  const enc = m ? m[1].toLowerCase() : 'utf-8';
  if (enc === 'utf-8' || enc === 'utf8') return buf.toString('utf8');
  if (iconv.encodingExists(enc)) return iconv.decode(buf, enc);
  return buf.toString('utf8');
}

function parseString(text) {
  const errors = [];
  const doc = new DOMParser({
    onError: (level, msg) => { if (level === 'fatalError' || level === 'error') errors.push(msg); },
  }).parseFromString(text, 'text/xml');
  if (!doc || !doc.documentElement || (errors.length && !doc.documentElement)) {
    throw new Error('Die Datei ist kein gültiges XML: ' + (errors[0] || ''));
  }
  return doc;
}
function parseFile(p) { return parseString(decode(fs.readFileSync(p))); }

function kids(e) { const out = []; if (!e) return out; for (let c = e.firstChild; c; c = c.nextSibling) if (c.nodeType === 1) out.push(c); return out; }
function els(e, name) { return kids(e).filter((c) => c.nodeName === name); }
function el(e, name) { return els(e, name)[0] || null; }
function attrs(e) { const out = []; for (let i = 0; i < e.attributes.length; i++) { const a = e.attributes[i]; out.push([a.name, a.value]); } return out; }
function attr(e, k) { return e && e.hasAttribute(k) ? e.getAttribute(k) : null; }
function setAttrs(e, list) {
  while (e.attributes.length) e.removeAttribute(e.attributes[0].name);
  for (const [k, v] of list) e.setAttribute(k, v);
}

function escAttr(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
    .replace(/\n/g, '&#xA;').replace(/\r/g, '&#xD;').replace(/\t/g, '&#x9;');
}
function escText(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
function textOf(e) {
  let t = ''; for (let c = e.firstChild; c; c = c.nextSibling) if (c.nodeType === 3 || c.nodeType === 4) t += c.nodeValue;
  return t.trim();
}

/// Eingerückte Ausgabe; style "etc": .NET-Stil wie ETC (`<X a="b" />`, 2 Leerzeichen),
/// style "pretty": wie Foundation (4 Leerzeichen, `<X a="b"/>`)
function serialize(e, indent = 0, style = 'pretty', nl = '\r\n') {
  const step = style === 'etc' ? 2 : 4;
  const padS = ' '.repeat(indent);
  let line = padS + '<' + e.nodeName;
  for (const [k, v] of attrs(e)) line += ` ${k}="${escAttr(v)}"`;
  const ch = kids(e), text = textOf(e);
  if (!ch.length && !text) return line + (style === 'etc' ? ' />' : '/>') + nl;
  if (!ch.length) return line + '>' + escText(text) + '</' + e.nodeName + '>' + nl;
  let out = line + '>' + nl;
  for (const k of ch) out += serialize(k, indent + step, style, nl);
  return out + padS + '</' + e.nodeName + '>' + nl;
}
/// Element als eine Zeile (wie Foundation xmlString, für die Kopfdaten in .etc-Knoten)
function oneLine(e) {
  let s = '<' + e.nodeName;
  for (const [k, v] of attrs(e)) s += ` ${k}="${escAttr(v)}"`;
  const ch = kids(e), text = textOf(e);
  if (!ch.length && !text) return s + '/>';
  return s + '>' + (ch.length ? ch.map(oneLine).join('') : escText(text)) + '</' + e.nodeName + '>';
}

module.exports = { decode, parseString, parseFile, kids, els, el, attrs, attr, setAttrs, serialize, oneLine, escAttr };
