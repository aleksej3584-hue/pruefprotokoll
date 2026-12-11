// Brücke zwischen Oberfläche und Hauptprozess
const { contextBridge, ipcRenderer, webUtils } = require('electron');
const call = async (name, ...a) => {
  const r = await ipcRenderer.invoke(name, ...a);
  if (!r.ok) throw new Error(r.error);
  return r.value;
};
contextBridge.exposeInMainWorld('api', {
  call,
  on: (ch, fn) => { const f = (e, ...a) => fn(...a); ipcRenderer.on(ch, f); return () => ipcRenderer.removeListener(ch, f); },
  filePath: (file) => { try { return webUtils.getPathForFile(file); } catch (e) { return ''; } },
});
