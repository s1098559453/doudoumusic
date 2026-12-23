const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('doudou', {
  http: (options) => ipcRenderer.invoke('http', options),
  getState: () => ipcRenderer.invoke('get-state'),
  saveState: (state) => ipcRenderer.invoke('save-state', state),
  getDownloadDir: () => ipcRenderer.invoke('get-download-dir'),
  pickFolder: () => ipcRenderer.invoke('pick-folder'),
  download: (req) => ipcRenderer.invoke('download', req),
  openFolder: (p) => ipcRenderer.invoke('open-folder', p),
  onDownloadProgress: (cb) => {
    const handler = (_e, data) => cb(data);
    ipcRenderer.on('download-progress', handler);
    return () => ipcRenderer.removeListener('download-progress', handler);
  }
});
