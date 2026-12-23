(function () {
  'use strict';
  const api = window.doudou;
  const audio = document.getElementById('audio');
  const $ = (id) => document.getElementById(id);

  const state = {
    page: 'home',
    chartId: 3778678,
    style: '伤感',
    searchQuery: '',
    searchResults: [],
    hotSongs: [],
    chartSongs: [],
    chartInfo: null,
    stylePlaylists: [],
    favorites: [],
    recent: [],
    playlists: [],
    queue: [],
    queueIndex: -1,
    playing: false,
    loading: false,
    repeatMode: 'all',
    downloadDir: '',
    dlState: {},
    jsState: {},
    lyrics: [],
    currentTime: 0,
    duration: 0
  };

  const CHARTS = [
    { id: 3778678, name: '热歌榜' },
    { id: 3779629, name: '新歌榜' },
    { id: 19723756, name: '飙升榜' },
    { id: 2884035, name: '原创榜' }
  ];
  const STYLES = ['伤感', '愉快', 'DJ', '摇滚', '民谣', '治愈', '电子', '说唱', '轻音乐', '怀旧', '古风', '放松', '运动', '校园', '爵士'];
  const STYLE_API = { '愉快': '快乐', 'DJ': '舞曲' };
  const GD_ENDPOINT = 'https://music-api.gdstudio.xyz/api.php';
  const NXKW_ENDPOINT = 'http://music.nxinxz.com/kw.php';
  const VKEYS_ENDPOINT = 'https://api.vkeys.cn/v2/music/tencent';

  function fmtDuration(sec) {
    sec = Number(sec) || 0;
    if (!isFinite(sec) || sec <= 0) return '0:00';
    const t = Math.round(sec);
    return Math.floor(t / 60) + ':' + String(t % 60).padStart(2, '0');
  }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }
  function toast(text) {
    const host = $('toastHost');
    host.innerHTML = '<div class="toast">' + esc(text) + '</div>';
    clearTimeout(toast._t);
    toast._t = setTimeout(() => { host.innerHTML = ''; }, 2200);
  }

  async function http(url, options) {
    const res = await api.http(Object.assign({ url: url, method: 'GET' }, options || {}));
    if (!res || res.status < 200 || res.status >= 300) throw new Error((res && res.error) || ('HTTP ' + (res && res.status)));
    return res.body;
  }
  function parseJSON(text) { try { return JSON.parse(text); } catch (e) { return null; } }
  function qs(base, params) {
    const parts = Object.keys(params).filter((k) => params[k] != null).map((k) => encodeURIComponent(k) + '=' + encodeURIComponent(params[k]));
    return base + (base.indexOf('?') >= 0 ? '&' : '?') + parts.join('&');
  }

  // ---------- NetEase metadata ----------
  function normalizeSong(raw) {
    const artists = (raw.ar || raw.artists || []).map((a) => a.name).filter(Boolean);
    const album = raw.al || raw.album || {};
    const id = String(raw.id != null ? raw.id : '');
    const dt = raw.dt != null ? raw.dt : (raw.duration != null ? raw.duration : 0);
    return {
      id: 'ne-' + id,
      source: 'netease',
      sourceId: id,
      title: raw.name || '',
      artist: artists.length ? artists.join(' / ') : '未知歌手',
      album: album.name || '',
      coverURL: album.picUrl ? album.picUrl.replace(/^http:\/\//, 'https://') : '',
      duration: (Number(dt) || 0) / 1000,
      fee: Number(raw.fee) || 0
    };
  }
  async function neSearch(keyword, limit) {
    const url = qs('https://music.163.com/api/cloudsearch/pc', { s: keyword, type: 1, limit: limit || 30, offset: 0 });
    const text = await http(url, { headers: { Referer: 'https://music.163.com/' } });
    const json = parseJSON(text);
    const songs = json && json.result && json.result.songs ? json.result.songs : [];
    return songs.map(normalizeSong);
  }
  async function neChart(playlistId, limit) {
    const res = await http('https://music.163.com/api/v6/playlist/detail', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', Referer: 'https://music.163.com/' },
      body: 'id=' + encodeURIComponent(playlistId) + '&n=' + encodeURIComponent(limit || 100) + '&s=0'
    });
    const json = parseJSON(res);
    const pl = json && json.playlist ? json.playlist : {};
    let tracks = pl.tracks || [];
    const trackIds = (pl.trackIds || []).slice(0, limit || 100).map((x) => x.id);
    if (trackIds.length > tracks.length) {
      const detail = await http(qs('https://music.163.com/api/song/detail', { ids: '[' + trackIds.join(',') + ']' }), { headers: { Referer: 'https://music.163.com/' } });
      const dj = parseJSON(detail);
      if (dj && Array.isArray(dj.songs) && dj.songs.length) tracks = dj.songs;
    }
    return {
      name: pl.name || '',
      coverURL: pl.coverImgUrl ? String(pl.coverImgUrl).replace(/^http:\/\//, 'https://') : '',
      songs: tracks.slice(0, limit || 100).map(normalizeSong)
    };
  }
  async function neStylePlaylists(category, limit) {
    const url = qs('https://music.163.com/api/playlist/list', { cat: category, order: 'hot', offset: 0, total: 'true', limit: limit || 12 });
    const text = await http(url, { headers: { Referer: 'https://music.163.com/' } });
    const json = parseJSON(text);
    const list = json && json.playlists ? json.playlists : [];
    return list.map((p) => ({
      id: p.id,
      name: p.name || '',
      coverURL: p.coverImgUrl ? String(p.coverImgUrl).replace(/^http:\/\//, 'https://') : '',
      playCount: p.playCount || 0,
      trackCount: p.trackCount || 0,
      creator: (p.creator && p.creator.nickname) || '网易云音乐'
    }));
  }

  // ---------- playback resolvers ----------
  function normalizeName(s) {
    return String(s || '').toLowerCase().replace(/[^\u4e00-\u9fa5a-z0-9]/g, '');
  }
  function simplify(s) {
    try {
      const u = new URL('https://example.com/?x=' + encodeURIComponent(s));
      return decodeURIComponent(u.searchParams.get('x') || s);
    } catch (e) { return String(s || ''); }
  }
  function primaryArtist(a) { return String(a || '').split(/[\/&、，,]/)[0].trim(); }
  const VARIANT_WORDS = ['伴奏', 'ktv', '纯音乐', '铃声', '翻唱', 'cover', 'dj', 'remix', '现场', 'live', '片段', '试听', '女声版', '男声版', '加速', '降调', '钢琴', '吉他'];
  function titleArtistOK(song, name, artistText) {
    const tt = normalizeName(song.title), ta = normalizeName(primaryArtist(song.artist));
    const ct = normalizeName(name), ca = normalizeName(artistText);
    if (!(ct === tt || ct.includes(tt) || tt.includes(ct))) return false;
    if (ta && !(ca.includes(ta) || ta.includes(ca))) return false;
    const lower = (String(name) + ' ' + String(artistText || '')).toLowerCase();
    if (VARIANT_WORDS.some((w) => lower.includes(w) && !String(song.title).toLowerCase().includes(w))) return false;
    return true;
  }
  async function probeSize(url) {
    const res = await api.http({ url: url, method: 'GET', headers: { Range: 'bytes=0-0' } });
    if (!res || res.status < 200 || res.status >= 300) return 0;
    const cr = res.headers && (res.headers['content-range'] || res.headers['Content-Range']);
    if (cr && cr.indexOf('/') >= 0) return parseInt(cr.split('/').pop(), 10) || 0;
    const cl = res.headers && (res.headers['content-length'] || res.headers['Content-Length']);
    return cl ? parseInt(cl, 10) || 0 : 0;
  }
  async function isFullLength(url, duration) {
    if (!(duration > 30)) return true;
    const total = await probeSize(url);
    if (!total) return true;
    return total >= duration * 8000;
  }

  // 1) 酷我官方搜索 + 星海接口
  async function kuwoSearch(keyword, limit) {
    const url = qs('https://search.kuwo.cn/r.s', {
      all: keyword, ft: 'music', itemset: 'web_2013', client: 'kt', pn: 0, rn: limit || 20,
      rformat: 'json', encoding: 'utf8', strategy: '2012', ver: 'mbox', vipver: 1,
      show_copyright_off: 1, isbang: 1, pcjson: 1
    });
    const text = await http(url, { headers: { Referer: 'https://www.kuwo.cn/' } });
    let json = parseJSON(text);
    if (!json) {
      try { json = JSON.parse(text.replace(/'/g, '"')); } catch (e) { json = null; }
    }
    const list = json && json.abslist ? json.abslist : [];
    return list.map((it) => ({
      rid: String(it.MUSICRID || '').replace('MUSIC_', ''),
      title: String(it.SONGNAME || ''),
      artist: String(it.ARTIST || '').replace(/\\u0026/g, ' & '),
      album: String(it.ALBUM || ''),
      duration: Number(it.DURATION) || 0
    })).filter((x) => x.rid && x.title);
  }
  async function resolveNXKuwo(song) {
    const keyword = (song.title + ' ' + primaryArtist(song.artist)).trim();
    const candidates = await kuwoSearch(keyword, 12);
    let best = null;
    for (const c of candidates) {
      if (!titleArtistOK(song, c.title, primaryArtist(c.artist))) continue;
      let score = normalizeName(c.title) === normalizeName(song.title) ? 100 : 60;
      if (song.duration > 0 && c.duration > 0) {
        const diff = Math.abs(c.duration - song.duration);
        if (diff <= 4) score += 30; else if (diff <= 12) score += 10;
      }
      if (!best || score > best.score) best = { score: score, rid: c.rid };
    }
    if (!best) return null;
    for (const level of ['higher', 'standard', 'exhigh', 'lossless']) {
      const url = qs(NXKW_ENDPOINT, { id: best.rid, level: level, type: 'mp3' });
      const res = await api.http({ url: url, method: 'GET', headers: { Range: 'bytes=0-0' } });
      if (!res || res.status < 200 || res.status >= 300) continue;
      const cr = res.headers && (res.headers['content-range'] || res.headers['Content-Range']);
      let total = cr && cr.indexOf('/') >= 0 ? parseInt(cr.split('/').pop(), 10) : 0;
      if (total && song.duration > 30 && total < song.duration * 8000) continue;
      // 实际播放时让 Chromium 自己跟随跳转，url 仍走原始接口
      return url;
    }
    return null;
  }

  // 2) GD JOOX
  async function gdRequest(params) {
    const url = qs(GD_ENDPOINT, params);
    for (let i = 0; i < 2; i++) {
      try {
        const text = await http(url, { headers: { Referer: 'https://music.gdstudio.xyz/' } });
        const json = parseJSON(text);
        if (json) return json;
      } catch (e) { }
    }
    return null;
  }
  async function resolveGDJoox(song) {
    const query = (song.title + ' ' + primaryArtist(song.artist)).trim();
    const list = await gdRequest({ types: 'search', source: 'joox', name: query, count: '10', pages: '1' });
    if (!Array.isArray(list)) return null;
    let best = null;
    for (const it of list) {
      const artists = Array.isArray(it.artist) ? it.artist.join('/') : '';
      if (!titleArtistOK(song, it.name || '', artists)) continue;
      let score = normalizeName(it.name) === normalizeName(song.title) ? 100 : 60;
      if (normalizeName(it.album || '') === normalizeName(song.album)) score += 10;
      if (!best || score > best.score) best = { score: score, id: it.id };
    }
    if (!best) return null;
    for (const br of ['320', '128']) {
      const j = await gdRequest({ types: 'url', source: 'joox', id: best.id, br: br });
      if (j && j.url) return String(j.url).replace(/^http:\/\//, 'https://');
    }
    return null;
  }

  // 3) 落月 QQ（快速直链，试听自动丢弃）
  async function resolveVkeysQQ(song) {
    const url = qs(VKEYS_ENDPOINT, { word: song.title + ' ' + primaryArtist(song.artist), choose: '1', quality: '8' });
    const text = await http(url);
    const json = parseJSON(text);
    if (!json || Number(json.code) !== 200 || !json.data) return null;
    const item = Array.isArray(json.data) ? json.data[0] : json.data;
    if (!item || String(item.quality || '').includes('试听')) return null;
    if (!titleArtistOK(song, item.song || '', item.singer || '')) return null;
    if (!item.url || String(item.url).indexOf('/RS02') >= 0) return null;
    return String(item.url).replace(/^http:\/\//, 'https://');
  }

  // 4) GD 网易云 / 自定义 JS
  async function resolveGDNetease(song) {
    if (song.source !== 'netease' || !song.sourceId) return null;
    for (const br of ['320', '128']) {
      const j = await gdRequest({ types: 'url', source: 'netease', id: song.sourceId, br: br });
      if (j && j.url) return String(j.url).replace(/^http:\/\//, 'https://');
    }
    return null;
  }
  function runUserJS(song) {
    if (!window.__userScript) return null;
    try {
      const fn = window.__userScript.resolve;
      if (typeof fn === 'function') {
        const r = fn(song);
        if (typeof r === 'string' && r) return r;
        if (r && typeof r.url === 'string' && r.url) return r.url;
      }
    } catch (e) { }
    return null;
  }
  async function resolveSong(song) {
    const tasks = [
      resolveNXKuwo(song).catch(() => null),
      resolveVkeysQQ(song).catch(() => null),
      resolveGDJoox(song).catch(() => null),
      resolveGDNetease(song).catch(() => null)
    ];
    const timeout = new Promise((resolve) => setTimeout(() => resolve(null), 12000));
    try {
      const urls = await Promise.race([
        Promise.all(tasks).then((arr) => arr), timeout
      ]);
      if (Array.isArray(urls)) {
        for (const u of urls) {
          if (u && await isFullLength(u, song.duration)) return u;
        }
      }
    } catch (e) { }
    const js = runUserJS(song);
    if (js && await isFullLength(js, song.duration)) return js;
    return null;
  }

  // ---------- audio playback ----------
  async function playSong(song, list) {
    state.queue = Array.isArray(list) && list.length ? list : [song];
    state.queueIndex = state.queue.findIndex((s) => s.id === song.id);
    if (state.queueIndex < 0) state.queueIndex = 0;
    await loadCurrent(true);
  }
  async function loadCurrent(autoPlay) {
    const song = state.queue[state.queueIndex];
    if (!song) return;
    state.loading = true;
    state.lyrics = [];
    renderPlayer();
    const url = await resolveSong(song);
    if (!url) {
      state.loading = false;
      state.playing = false;
      renderPlayer();
      toast('《' + song.title + '》暂无原版完整音源，已停止');
      return;
    }
    audio.src = url;
    if (autoPlay) {
      try { await audio.play(); state.playing = true; } catch (e) { state.playing = false; }
    }
    state.loading = false;
    renderPlayer();
    loadLyrics(song);
  }
  async function loadLyrics(song) {
    try {
      let lyricId = song.sourceId;
      if (song.source !== 'netease' || !lyricId) {
        const r = await neSearch(song.title + ' ' + song.artist, 1);
        lyricId = r && r[0] ? r[0].sourceId : '';
      }
      if (!lyricId) return;
      const text = await http('https://music.163.com/api/song/lyric?id=' + encodeURIComponent(lyricId) + '&lv=-1&kv=-1&tv=-1');
      const json = parseJSON(text);
      if (json && json.lrc && json.lrc.lyric) state.lyrics = json.lrc.lyric.split('\n').map((l) => l.trim()).filter(Boolean).slice(0, 80);
    } catch (e) { }
  }
  function togglePlay() {
    if (!audio.src) {
      if (state.queue.length) loadCurrent(true);
      return;
    }
    if (audio.paused) { audio.play(); state.playing = true; } else { audio.pause(); state.playing = false; }
    renderPlayer();
  }
  function nextSong(auto) {
    if (!state.queue.length) return;
    if (state.queueIndex + 1 < state.queue.length) state.queueIndex += 1;
    else if (state.repeatMode === 'all') state.queueIndex = 0;
    else { audio.pause(); state.playing = false; renderPlayer(); return; }
    loadCurrent(true);
  }
  function prevSong() {
    if (!state.queue.length) return;
    if (audio.currentTime > 3) { audio.currentTime = 0; return; }
    state.queueIndex = state.queueIndex > 0 ? state.queueIndex - 1 : (state.repeatMode === 'all' ? state.queue.length - 1 : 0);
    loadCurrent(true);
  }

  // ---------- downloads ----------
  async function downloadSong(song) {
    if (state.dlState[song.id] === 'downloading') return;
    state.dlState[song.id] = 'resolving';
    renderContentIfMatches();
    const url = await resolveSong(song);
    if (!url) { state.dlState[song.id] = 'failed'; renderContentIfMatches(); toast('《' + song.title + '》没有原版音频，下载失败'); return; }
    state.dlState[song.id] = 'downloading';
    const res = await api.download({ url: url, filename: song.artist + ' - ' + song.title + '.mp3', dir: state.downloadDir });
    if (res && res.ok) { state.dlState[song.id] = 'done'; toast('已下载：' + res.path); }
    else { state.dlState[song.id] = 'failed'; toast('下载失败：' + (res && res.error || '')); }
    renderContentIfMatches();
  }
  function renderContentIfMatches() {
    if (['home', 'charts', 'search', 'library', 'playlist', 'style'].includes(state.page)) renderPage();
  }
  api.onDownloadProgress((data) => { if (data && data.filename) { /* progress hook */ } });

  // ---------- persistence ----------
  let saveTimer = null;
  function saveSoon() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => {
      api.saveState({
        favorites: state.favorites,
        recent: state.recent,
        playlists: state.playlists,
        downloadDir: state.downloadDir,
        repeatMode: state.repeatMode
      });
    }, 300);
  }
  function recordRecent(song) {
    state.recent = [song].concat(state.recent.filter((s) => s.id !== song.id)).slice(0, 100);
    saveSoon();
  }
  function toggleFavorite(song) {
    const exists = state.favorites.some((s) => s.id === song.id);
    state.favorites = exists ? state.favorites.filter((s) => s.id !== song.id) : [song].concat(state.favorites);
    saveSoon();
    renderPage();
  }
  function openAddPlaylist(song) {
    const host = $('modalHost');
    const rows = state.playlists.map((pl) => '<div class="row" data-pl="' + esc(pl.id) + '"><span style="flex:1">' + esc(pl.name) + '</span><span style="color:#4fd8ff">加入</span></div>').join('');
    host.innerHTML = '<div class="modal-bg"><div class="modal"><h3>添加到歌单</h3><div class="row"><input id="newPlName" placeholder="新建歌单名称"><button class="btn primary" id="newPlBtn">创建并加入</button></div>' + rows + '<div style="text-align:right;margin-top:12px"><button class="btn" id="closeModal">关闭</button></div></div></div>';
    const close = () => { host.innerHTML = ''; };
    $('closeModal').onclick = close;
    host.querySelector('.modal-bg').onclick = (e) => { if (e.target.classList.contains('modal-bg')) close(); };
    $('newPlBtn').onclick = () => {
      const name = $('newPlName').value.trim();
      if (!name) return;
      const pl = { id: 'pl-' + Date.now(), name: name, songs: [song] };
      state.playlists.unshift(pl); saveSoon(); close(); toast('已加入歌单：' + name);
    };
    host.querySelectorAll('[data-pl]').forEach((row) => {
      row.onclick = () => {
        const pl = state.playlists.find((p) => p.id === row.getAttribute('data-pl'));
        if (pl && !pl.songs.some((s) => s.id === song.id)) pl.songs.push(song);
        saveSoon(); close(); toast('已加入歌单：' + (pl && pl.name));
      };
    });
  }

  // ---------- views ----------
  function songRow(song, index, queue, showRemove) {
    const isCur = state.queue[state.queueIndex] && state.queue[state.queueIndex].id === song.id;
    const dl = state.dlState[song.id];
    const dlText = dl === 'downloading' ? '...' : (dl === 'resolving' ? '…' : (dl === 'done' ? '✓' : (dl === 'failed' ? '!' : '⬇')));
    const dlCls = dl === 'done' ? ' done' : (dl === 'failed' ? ' fail' : '');
    const fav = state.favorites.some((s) => s.id === song.id);
    return '<div class="song' + (isCur ? ' playing' : '') + '" data-song="' + esc(song.id) + '" data-idx="' + index + '">' +
      '<div class="num' + (index < 3 ? ' top' : '') + '">' + (index + 1) + '</div>' +
      '<img class="cover" src="' + esc(song.coverURL || '') + '" onerror="this.style.opacity=0">' +
      '<div class="meta"><div class="title">' + esc(song.title) + (song.fee === 1 || song.fee === 4 ? '<span class="tag">VIP</span>' : '') + '</div><div class="artist">' + esc(song.artist) + ' · ' + fmtDuration(song.duration) + '</div></div>' +
      '<button class="icon" data-act="fav" title="收藏">' + (fav ? '♥' : '♡') + '</button>' +
      '<button class="icon" data-act="add" title="添加到歌单">＋</button>' +
      '<button class="icon' + dlCls + '" data-act="dl" title="下载 MP3">' + dlText + '</button>' +
      (showRemove ? '<button class="icon" data-act="remove" title="移除">✕</button>' : '') +
      '</div>';
  }
  function bindSongRows(container, queue, showRemove) {
    container.querySelectorAll('.song').forEach((row) => {
      const idx = parseInt(row.getAttribute('data-idx'), 10);
      const song = queue[idx];
      if (!song) return;
      row.querySelectorAll('[data-act]').forEach((btn) => btn.addEventListener('click', (e) => {
        e.stopPropagation();
        const act = btn.getAttribute('data-act');
        if (act === 'fav') toggleFavorite(song);
        else if (act === 'add') openAddPlaylist(song);
        else if (act === 'dl') downloadSong(song);
        else if (act === 'remove' && showRemove) showRemove(song, idx);
      }));
      row.addEventListener('click', () => { playSong(song, queue); renderPage(); });
    });
  }
  function card(cover, name, sub, onClick) {
    return '<div class="card" data-card="1"><img src="' + esc(cover || '') + '" onerror="this.style.opacity=0"><div class="name">' + esc(name) + '</div><div class="sub">' + esc(sub || '') + '</div></div>';
  }
  function renderSide() {
    const side = $('side');
    side.innerHTML = '<h3>发现</h3>' +
      '<button data-side="home" class="' + (state.page === 'home' ? 'active' : '') + '">首页</button>' +
      '<button data-side="charts" class="' + (state.page === 'charts' ? 'active' : '') + '">榜单</button>' +
      '<button data-side="search" class="' + (state.page === 'search' ? 'active' : '') + '">搜索</button>' +
      '<button data-side="library" class="' + (state.page === 'library' ? 'active' : '') + '">我的音乐</button>' +
      '<h3>我的歌单</h3>' +
      (state.playlists.length ? state.playlists.map((p) => '<button data-plside="' + esc(p.id) + '">' + esc(p.name) + ' · ' + p.songs.length + '</button>').join('') : '<button disabled style="opacity:.4">还没有歌单</button>');
    side.querySelectorAll('[data-side]').forEach((b) => b.onclick = () => { state.page = b.getAttribute('data-side'); renderAll(); });
    side.querySelectorAll('[data-plside]').forEach((b) => b.onclick = () => { openUserPlaylist(b.getAttribute('data-plside')); });
  }
  function renderPage() {
    const c = $('content');
    if (state.page === 'home') return renderHome(c);
    if (state.page === 'charts') return renderCharts(c);
    if (state.page === 'search') return renderSearch(c);
    if (state.page === 'library') return renderLibrary(c);
    if (state.page === 'playlist') return renderUserPlaylist(c);
    if (state.page === 'style') return renderStylePlaylist(c);
    if (state.page === 'chart') return renderChartDetail(c);
  }
  function renderHome(c) {
    c.innerHTML = '<div class="section-title"><h2>热歌推荐</h2><span>热歌榜 Top 12</span></div><div class="cards" id="hotCards"></div>' +
      '<div class="section-title" style="margin-top:24px"><h2>风格推荐</h2><span>伤感 · 愉快 · DJ · 摇滚 · 民谣 · 治愈 …</span></div>' +
      '<div class="chips" id="styleChips">' + STYLES.map((s) => '<button class="chip' + (s === state.style ? ' active' : '') + '" data-style="' + s + '">' + s + '</button>').join('') + '</div>' +
      '<div class="cards" id="styleCards"></div>';
    c.querySelectorAll('[data-style]').forEach((b) => b.onclick = async () => { state.style = b.getAttribute('data-style'); renderHome(c); loadStyle(); });
    const hot = $('hotCards');
    hot.innerHTML = state.hotSongs.length ? state.hotSongs.map((s) => '<div class="card" data-hot="' + esc(s.id) + '"><img src="' + esc(s.coverURL) + '" onerror="this.style.opacity=0"><div class="name">' + esc(s.title) + '</div><div class="sub">' + esc(s.artist) + '</div></div>').join('') : '<div class="empty">正在加载热歌…</div>';
    hot.querySelectorAll('[data-hot]').forEach((el) => el.onclick = () => { const s = state.hotSongs.find((x) => x.id === el.getAttribute('data-hot')); if (s) playSong(s, state.hotSongs); });
    const sc = $('styleCards');
    sc.innerHTML = state.stylePlaylists.length ? state.stylePlaylists.map((p) => card(p.coverURL, p.name, p.creator + ' · ' + p.trackCount + '首')).join('') : '<div class="empty">正在加载风格歌单…</div>';
    sc.querySelectorAll('.card').forEach((el, i) => el.onclick = () => openStylePlaylist(state.stylePlaylists[i]));
    if (!state.hotSongs.length) loadHot();
    if (!state.stylePlaylists.length) loadStyle();
  }
  async function loadHot() {
    try { const d = await neChart(3778678, 12); state.hotSongs = d.songs; } catch (e) { state.hotSongs = []; }
    if (state.page === 'home') renderPage();
  }
  async function loadStyle() {
    try { state.stylePlaylists = await neStylePlaylists(STYLE_API[state.style] || state.style, 12); } catch (e) { state.stylePlaylists = []; }
    if (state.page === 'home') renderPage();
  }
  async function openStylePlaylist(pl) {
    state.selectedPlaylist = pl; state.selectedSongs = []; state.selectedLoading = true; state.page = 'style'; renderAll();
    try { const d = await neChart(pl.id, 50); state.selectedSongs = d.songs; state.selectedName = d.name || pl.name; } catch (e) { state.selectedSongs = []; }
    state.selectedLoading = false; renderAll();
  }
  function renderStylePlaylist(c) {
    const pl = state.selectedPlaylist || {};
    c.innerHTML = '<div class="section-title"><h2>' + esc(pl.name || '歌单') + '</h2><span>' + esc(pl.creator || '') + ' · ' + esc(pl.trackCount || '') + ' 首</span></div>' +
      '<button class="btn primary" id="playAllStyle" style="margin-bottom:14px">播放全部</button>' +
      (state.selectedLoading ? '<div class="empty">正在加载歌曲…</div>' : (state.selectedSongs.length ? '<div class="songlist" id="songList"></div>' : '<div class="empty">这个歌单暂时没有歌曲</div>'));
    if (state.selectedSongs.length) {
      $('songList').innerHTML = state.selectedSongs.map((s, i) => songRow(s, i, state.selectedSongs)).join('');
      bindSongRows($('songList'), state.selectedSongs);
      $('playAllStyle').onclick = () => { if (state.selectedSongs[0]) { playSong(state.selectedSongs[0], state.selectedSongs); renderPage(); } };
    }
  }
  function renderCharts(c) {
    c.innerHTML = '<div class="section-title"><h2>排行榜</h2><span>' + CHARTS.map((x) => x.name).join(' · ') + '</span></div><div class="cards" id="chartCards"></div>' +
      (state.chartSongs.length ? '<div class="section-title" style="margin-top:22px"><h2>' + esc(state.chartInfo || '') + '</h2><span>' + state.chartSongs.length + ' 首</span></div><div class="songlist" id="chartSongs"></div>' : '');
    const cc = $('chartCards');
    cc.innerHTML = CHARTS.map((ch) => '<div class="card" data-chart="' + ch.id + '"><img src=""><div class="name">' + ch.name + '</div><div class="sub">实时更新</div></div>').join('');
    cc.querySelectorAll('[data-chart]').forEach((el) => el.onclick = async () => {
      state.chartId = parseInt(el.getAttribute('data-chart'), 10); state.chartSongs = []; renderCharts(c);
      try { const d = await neChart(state.chartId, 100); state.chartSongs = d.songs; state.chartInfo = d.name; } catch (e) { state.chartSongs = []; }
      renderCharts(c);
    });
    if (state.chartSongs.length) {
      $('chartSongs').innerHTML = state.chartSongs.map((s, i) => songRow(s, i, state.chartSongs)).join('');
      bindSongRows($('chartSongs'), state.chartSongs);
    }
    if (!state.chartSongs.length) {
      neChart(state.chartId, 100).then((d) => { state.chartSongs = d.songs; state.chartInfo = d.name; if (state.page === 'charts') renderCharts(c); }).catch(() => { });
    }
  }
  function renderSearch(c) {
    c.innerHTML = '<div class="section-title"><h2>搜索</h2><span>' + (state.searchQuery ? '关键词：' + esc(state.searchQuery) : '输入歌名或歌手') + '</span></div>' +
      (state.searchLoading ? '<div class="empty">搜索中…</div>' : (state.searchResults.length ? '<div class="songlist" id="searchList"></div>' : '<div class="empty">' + (state.searchQuery ? '没有找到歌曲' : '') + '</div>'));
    if (state.searchResults.length) {
      $('searchList').innerHTML = state.searchResults.map((s, i) => songRow(s, i, state.searchResults)).join('');
      bindSongRows($('searchList'), state.searchResults);
    }
  }
  async function doSearch(keyword) {
    state.searchQuery = keyword; state.searchLoading = true; state.searchResults = []; state.page = 'search'; renderAll();
    try { state.searchResults = await neSearch(keyword, 30); } catch (e) { state.searchResults = []; }
    state.searchLoading = false; renderAll();
  }
  function renderLibrary(c) {
    c.innerHTML = '<div class="section-title"><h2>我的音乐</h2><span>收藏 · 歌单 · 最近播放</span></div>' +
      '<div class="section-title" style="margin-top:14px"><h2>我的收藏</h2><span>' + state.favorites.length + ' 首</span></div>' +
      (state.favorites.length ? '<div class="songlist" id="favList"></div>' : '<div class="empty">还没有收藏歌曲</div>') +
      '<div class="section-title" style="margin-top:22px"><h2>我的歌单</h2><span>' + state.playlists.length + ' 个</span></div>' +
      '<div class="cards" id="plCards">' + state.playlists.map((p) => card((p.songs[0] && p.songs[0].coverURL) || '', p.name, p.songs.length + ' 首')).join('') + '</div>' +
      '<div class="section-title" style="margin-top:22px"><h2>最近播放</h2><span>' + state.recent.length + ' 首</span></div>' +
      (state.recent.length ? '<div class="songlist" id="recentList"></div>' : '<div class="empty">还没有播放记录</div>') +
      '<div class="section-title" style="margin-top:22px"><h2>设置</h2></div>' +
      '<div class="row" style="display:flex;gap:10px;align-items:center;margin-bottom:14px"><button class="btn" id="btnPickDir">选择下载目录</button><span style="font-size:12px;color:rgba(255,255,255,.5)">' + esc(state.downloadDir || '') + '</span></div>' +
      '<button class="btn" id="btnImportJS">导入 .js 音源</button>';
    if (state.favorites.length) {
      $('favList').innerHTML = state.favorites.map((s, i) => songRow(s, i, state.favorites)).join('');
      bindSongRows($('favList'), state.favorites);
    }
    if (state.recent.length) {
      $('recentList').innerHTML = state.recent.map((s, i) => songRow(s, i, state.recent)).join('');
      bindSongRows($('recentList'), state.recent);
    }
    $('plCards').querySelectorAll('.card').forEach((el, i) => el.onclick = () => openUserPlaylist(state.playlists[i].id));
    $('btnPickDir').onclick = async () => { const dir = await api.pickFolder(); if (dir) { state.downloadDir = dir; saveSoon(); renderPage(); } };
    $('btnImportJS').onclick = () => $('jsPicker').click();
  }
  function openUserPlaylist(id) {
    state.selectedUserPlaylistId = id; state.page = 'playlist'; renderAll();
  }
  function renderUserPlaylist(c) {
    const pl = state.playlists.find((p) => p.id === state.selectedUserPlaylistId);
    if (!pl) { c.innerHTML = '<div class="empty">歌单不存在</div>'; return; }
    c.innerHTML = '<div class="section-title"><h2>' + esc(pl.name) + '</h2><span>' + pl.songs.length + ' 首</span></div>' +
      (pl.songs.length ? '<button class="btn primary" id="playAllPl" style="margin-bottom:14px">播放全部</button><div class="songlist" id="plSongList"></div>' : '<div class="empty">歌单还是空的</div>');
    if (pl.songs.length) {
      $('plSongList').innerHTML = pl.songs.map((s, i) => songRow(s, i, pl.songs, (song, idx) => { pl.songs.splice(idx, 1); saveSoon(); renderAll(); })).join('');
      bindSongRows($('plSongList'), pl.songs, (song, idx) => { pl.songs.splice(idx, 1); saveSoon(); renderAll(); });
      $('playAllPl').onclick = () => { playSong(pl.songs[0], pl.songs); renderPage(); };
    }
  }
  function renderPlayer() {
    const song = state.queue[state.queueIndex];
    if (!song) { $('pTitle').textContent = '未播放'; $('pArtist').textContent = '选择一首歌开始'; $('pCover').src = ''; return; }
    $('pTitle').textContent = song.title;
    $('pArtist').textContent = song.artist;
    $('pCover').src = song.coverURL || '';
    $('pPlay').textContent = state.playing ? '⏸' : '▶';
    $('pDur').textContent = fmtDuration(state.duration || song.duration);
    $('pCur').textContent = fmtDuration(state.currentTime);
    $('pSeek').value = state.duration > 0 ? Math.min(100, (state.currentTime / state.duration) * 100) : 0;
    $('pDir').textContent = state.downloadDir || '';
    $('pMode').textContent = state.repeatMode === 'one' ? '🔂' : (state.repeatMode === 'off' ? '➡' : '🔁');
  }
  function renderAll() { renderSide(); renderPage(); renderPlayer(); }

  // ---------- events ----------
  $('nav').querySelectorAll('button').forEach((b) => b.onclick = () => {
    state.page = b.getAttribute('data-page');
    $('nav').querySelectorAll('button').forEach((x) => x.classList.toggle('active', x === b));
    renderAll();
    if (state.page === 'charts' && !state.chartSongs.length) renderCharts($('content'));
    if (state.page === 'library') renderLibrary($('content'));
  });
  $('btnSearch').onclick = () => { const v = $('globalSearch').value.trim(); if (v) doSearch(v); };
  $('globalSearch').addEventListener('keydown', (e) => { if (e.key === 'Enter') { const v = e.target.value.trim(); if (v) doSearch(v); } });
  $('pPlay').onclick = togglePlay;
  $('pNext').onclick = () => nextSong(false);
  $('pPrev').onclick = prevSong;
  $('pMode').onclick = () => {
    state.repeatMode = state.repeatMode === 'all' ? 'one' : (state.repeatMode === 'one' ? 'off' : 'all');
    toast(state.repeatMode === 'all' ? '列表循环' : (state.repeatMode === 'one' ? '单曲循环' : '顺序播放'));
    saveSoon(); renderPlayer();
  };
  $('pSeek').addEventListener('input', (e) => { if (state.duration > 0) audio.currentTime = (Number(e.target.value) / 100) * state.duration; });
  $('btnDir').onclick = async () => { const dir = await api.pickFolder(); if (dir) { state.downloadDir = dir; saveSoon(); renderPlayer(); if (state.page === 'library') renderPage(); } };
  $('jsPicker').addEventListener('change', async (e) => {
    const file = e.target.files[0]; if (!file) return;
    const text = await file.text();
    try {
      window.__userScript = {};
      const fn = new Function('song', 'httpGet', text);
      const resolveMatch = text.match(/function\s+resolve\s*\(/);
      if (resolveMatch) {
        const factory = new Function(text + '; return typeof resolve === "function" ? resolve : null;');
        window.__userScript.resolve = factory();
        toast('已导入 JS 音源：' + file.name);
      } else { toast('脚本里需要定义 function resolve(song)'); }
    } catch (err) { toast('JS 脚本加载失败：' + err.message); }
    e.target.value = '';
  });
  audio.addEventListener('timeupdate', () => { state.currentTime = audio.currentTime; state.duration = audio.duration || state.duration; renderPlayer(); });
  audio.addEventListener('loadedmetadata', () => { state.duration = audio.duration || state.duration; renderPlayer(); });
  audio.addEventListener('play', () => { state.playing = true; const s = state.queue[state.queueIndex]; if (s) { recordRecent(s); } renderPlayer(); });
  audio.addEventListener('pause', () => { state.playing = false; renderPlayer(); });
  audio.addEventListener('ended', () => nextSong(true));
  audio.addEventListener('error', () => { toast('播放失败，正在尝试下一首…'); nextSong(true); });

  (async function init() {
    const saved = await api.getState() || {};
    state.favorites = saved.favorites || [];
    state.recent = saved.recent || [];
    state.playlists = saved.playlists || [];
    state.repeatMode = saved.repeatMode || 'all';
    state.downloadDir = saved.downloadDir || await api.getDownloadDir();
    renderAll();
    try { const d = await neChart(3778678, 12); state.hotSongs = d.songs; if (state.page === 'home') renderPage(); } catch (e) { }
    try { state.stylePlaylists = await neStylePlaylists(STYLE_API[state.style] || state.style, 12); if (state.page === 'home') renderPage(); } catch (e) { }
    document.querySelectorAll('.nav button').forEach((b) => b.classList.toggle('active', b.getAttribute('data-page') === state.page));
  })();
})();
