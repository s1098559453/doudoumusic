const { app, BrowserWindow, ipcMain, dialog, shell } = require('electron');
const fs = require('fs');
const fsp = fs.promises;
const path = require('path');
const http = require('http');
const https = require('https');
const { URL } = require('url');

const MOBILE_UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
app.commandLine.appendSwitch('disable-features', 'OutOfBlinkCors');
app.userAgentFallback = MOBILE_UA;

let mainWindow = null;

function stateFile() {
  return path.join(app.getPath('userData'), 'doudou-state.json');
}

async function readState() {
  try {
    return JSON.parse(await fsp.readFile(stateFile(), 'utf8'));
  } catch (e) {
    return {};
  }
}

async function writeState(state) {
  await fsp.mkdir(path.dirname(stateFile()), { recursive: true });
  await fsp.writeFile(stateFile(), JSON.stringify(state), 'utf8');
}

function requestOnce(targetUrl, method, headers, body, redirects) {
  return new Promise((resolve, reject) => {
    let parsed;
    try { parsed = new URL(targetUrl); } catch (e) { reject(new Error('bad url')); return; }
    const lib = parsed.protocol === 'https:' ? https : http;
    const req = lib.request(parsed, {
      method: method || 'GET',
      headers: Object.assign({ 'User-Agent': MOBILE_UA, 'Accept': '*/*', 'Accept-Encoding': 'identity' }, headers || {}),
      timeout: 15000
    }, (res) => {
      if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location && redirects > 0) {
        const next = new URL(res.headers.location, targetUrl).toString();
        res.resume();
        requestOnce(next, method === 'POST' ? 'GET' : method, headers, body, redirects - 1).then(resolve, reject);
        return;
      }
      const chunks = [];
      res.on('data', (c) => { if (chunks.length < 512) chunks.push(c); });
      res.on('end', () => {
        const buf = Buffer.concat(chunks);
        resolve({
          status: res.statusCode || 0,
          headers: res.headers,
          body: buf.toString('utf8'),
          finalUrl: targetUrl
        });
      });
    });
    req.on('timeout', () => { req.destroy(new Error('timeout')); });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

async function httpRequest(options) {
  const { url, method, headers, body } = options || {};
  if (!url) return { status: 0, headers: {}, body: '', finalUrl: '', error: 'missing url' };
  try {
    const res = await requestOnce(url, (method || 'GET').toUpperCase(), headers, body, 6);
    return res;
  } catch (e) {
    return { status: 0, headers: {}, body: '', finalUrl: url, error: String(e && e.message || e) };
  }
}

function defaultDownloadDir() {
  return path.join(app.getPath('music'), '豆豆音乐');
}

async function downloadFile(url, filename, dir, event) {
  const targetDir = dir || defaultDownloadDir();
  await fsp.mkdir(targetDir, { recursive: true });
  let safe = String(filename || 'doudou-audio').replace(/[\\/:*?"<>|]/g, '_').slice(0, 120);
  let target = path.join(targetDir, safe);
  let idx = 2;
  const ext = path.extname(safe);
  const base = ext ? safe.slice(0, -ext.length) : safe;
  while (fs.existsSync(target)) {
    target = path.join(targetDir, base + ' (' + idx + ')' + ext);
    idx += 1;
  }
  return new Promise((resolve, reject) => {
    const run = (targetUrl, redirects) => {
      let parsed;
      try { parsed = new URL(targetUrl); } catch (e) { reject(new Error('bad url')); return; }
      const lib = parsed.protocol === 'https:' ? https : http;
      const req = lib.get(parsed, {
        headers: {
          'User-Agent': MOBILE_UA,
          'Accept': '*/*',
          'Accept-Encoding': 'identity',
          'Referer': parsed.host.includes('joox.com') ? 'https://www.joox.com/' : 'https://y.qq.com/'
        },
        timeout: 30000
      }, (res) => {
        if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location && redirects > 0) {
          res.resume();
          run(new URL(res.headers.location, targetUrl).toString(), redirects - 1);
          return;
        }
        if (res.statusCode < 200 || res.statusCode >= 300) {
          res.resume();
          reject(new Error('HTTP ' + res.statusCode));
          return;
        }
        const total = parseInt(res.headers['content-length'] || '0', 10);
        let received = 0;
        const out = fs.createWriteStream(target);
        res.on('data', (chunk) => {
          received += chunk.length;
          if (total > 0 && event) event.sender.send('download-progress', { filename: safe, progress: Math.min(1, received / total) });
        });
        res.pipe(out);
        out.on('finish', () => {
          out.close(() => resolve({ path: target, size: received }));
        });
        res.on('error', reject);
      });
      req.on('timeout', () => req.destroy(new Error('timeout')));
      req.on('error', reject);
    };
    run(url, 6);
  });
}

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1180,
    height: 800,
    minWidth: 960,
    minHeight: 640,
    backgroundColor: '#0a0918',
    title: '豆豆音乐',
    icon: path.join(__dirname, 'renderer', 'icon.png'),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      webSecurity: false,
      backgroundThrottling: false
    }
  });
  mainWindow.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  mainWindow.on('closed', () => { mainWindow = null; });
}

app.whenReady().then(() => {
  ipcMain.handle('http', async (_e, options) => httpRequest(options));
  ipcMain.handle('get-state', async () => readState());
  ipcMain.handle('save-state', async (_e, state) => { await writeState(state); return true; });
  ipcMain.handle('get-download-dir', async () => defaultDownloadDir());
  ipcMain.handle('pick-folder', async () => {
    const result = await dialog.showOpenDialog(mainWindow, { properties: ['openDirectory', 'createDirectory'], title: '选择下载目录' });
    return result.canceled ? null : result.filePaths[0];
  });
  ipcMain.handle('download', async (event, req) => {
    try {
      const res = await downloadFile(req.url, req.filename, req.dir, event);
      return { ok: true, path: res.path, size: res.size };
    } catch (e) {
      return { ok: false, error: String(e && e.message || e) };
    }
  });
  ipcMain.handle('open-folder', async (_e, p) => { if (p) shell.showItemInFolder(p); });

  createWindow();
  app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});

app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
