// PDF-Ausgaben: Einstieg für den Hauptprozess
const fs = require('fs');
const path = require('path');
const PDFDocument = require('pdfkit');
const { Kit, imageInfo } = require('./text');
const ETCR = require('./etcreport');

/// Hilfen für Bilder; `env` = { imageDir, convert(path)→Buffer|null, etcLogo }
function makeDeps(doc, env) {
  const kit = new Kit(doc);
  const cache = new Map();
  const S = require('../../shared/core').S;
  return {
    kit,
    image(p) {
      if (cache.has(p)) return cache.get(p);
      let info = null;
      try {
        let buf = fs.readFileSync(p);
        const isJpg = buf[0] === 0xFF && buf[1] === 0xD8, isPng = buf[0] === 0x89 && buf[1] === 0x50;
        if (!isJpg && !isPng && env.convert) buf = env.convert(p);
        if (buf) info = imageInfo(doc, buf);
      } catch (e) { info = null; }
      cache.set(p, info);
      return info;
    },
    imageFile(name) {
      if (!name) return null;
      const p = path.join(env.imageDir, name);
      return fs.existsSync(p) ? p : null;
    },
    logo() {
      const own = S('an.logo');
      if (own && fs.existsSync(own)) return own;
      if (!S('an.etcLogoAus') && env.etcLogo && fs.existsSync(env.etcLogo)) return env.etcLogo;
      return null;
    },
    briefkopf() {
      const p = S('vp.briefkopf');
      if (p && fs.existsSync(p)) return p;
      const d = path.join(path.dirname(env.imageDir), 'Briefkopf.png');
      return fs.existsSync(d) ? d : null;
    },
  };
}

function finish(doc, file, title) {
  return new Promise((resolve, reject) => {
    const out = fs.createWriteStream(file);
    out.on('finish', resolve); out.on('error', reject);
    doc.pipe(out);
    doc.end();
  });
}
function newDoc(title) {
  return new PDFDocument({ autoFirstPage: false, margin: 0, info: { Title: title, Producer: 'Prüfprotokoll' } });
}

async function writeETC(customer, file, env, variantName) {
  const variant = ETCR.variantOf(variantName || customer.props.protokollvorlage || '');
  const doc = newDoc('Prüfprotokoll ' + customer.name);
  const deps = makeDeps(doc, env);
  const pages = ETCR.render(customer, variant, deps);
  ETCR.drawPages(customer, variant, pages, deps);
  await finish(doc, file);
}

async function writeVP(v, customer, file, env, layout) {
  const doc = newDoc('Verteiler Prüfung ' + v.name);
  const deps = makeDeps(doc, env);
  const mod = layout === 'klassisch' ? require('./vpclassic') : require('./vpmodern');
  mod.write(v, customer, deps);
  // Messwerte: Original-ETC-Messwerttabelle (nur dieser Verteiler)
  let etcTabelle = false;
  const hatKreise = v.children.some((c) => c.kind === 'stromkreis' || c.kind === 'rcd') || v.kind === 'stromkreis';
  if (hatKreise && ETCR.available()) {
    etcTabelle = true;
    const wrap = Object.assign({}, customer || { id: 'x', kind: 'kunde', name: '', props: {}, children: [], records: [] });
    wrap.children = [v];
    const pages = ETCR.render(wrap, 'stromkreis', deps);
    ETCR.drawPages(wrap, 'stromkreis', pages, deps, pages.length > 1 ? 1 : 0);
  }
  await finish(doc, file);
  return { etcTabelle: etcTabelle || !hatKreise };
}

async function writeBarcodes(customer, file) {
  const doc = newDoc('Barcodeliste ' + customer.name);
  require('./barcode').write(customer, new Kit(doc));
  await finish(doc, file);
}

/// Kurzprotokoll: HTML (shared/report.js) über Chromium als A4 quer drucken (nur im Electron-Hauptprozess)
async function writeCompact(customer, file) {
  const { BrowserWindow } = require('electron');
  const html = require('../../shared/report').html(customer);
  const win = new BrowserWindow({ show: false, webPreferences: { javascript: false } });
  try {
    await win.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(html));
    const pdf = await win.webContents.printToPDF({ landscape: true, pageSize: 'A4', printBackground: true, preferCSSPageSize: true });
    fs.writeFileSync(file, pdf);
  } finally { win.destroy(); }
}

module.exports = { writeETC, writeVP, writeBarcodes, writeCompact };
