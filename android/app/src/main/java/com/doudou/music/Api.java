package com.doudou.music;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.ArrayList;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

/**
 * 网易云元数据 + 内置音源解析（酷我星海 / 落月QQ / GD JOOX / GD 网易云），与 iOS 版同一套兜底顺序。
 */
final class Api {
    static final String UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
    private static final ExecutorService POOL = Executors.newFixedThreadPool(6);

    static final class Song {
        String id, title, artist, album, cover, sourceId;
        long duration;
        int fee;

        JSONObject toJson() {
            try {
                JSONObject o = new JSONObject();
                o.put("id", id).put("title", title).put("artist", artist).put("album", album)
                        .put("cover", cover).put("sourceId", sourceId).put("duration", duration).put("fee", fee);
                return o;
            } catch (Exception e) { return new JSONObject(); }
        }

        static Song fromJson(JSONObject o) {
            Song s = new Song();
            s.id = o.optString("id"); s.title = o.optString("title"); s.artist = o.optString("artist");
            s.album = o.optString("album"); s.cover = o.optString("cover"); s.sourceId = o.optString("sourceId");
            s.duration = o.optLong("duration"); s.fee = o.optInt("fee");
            return s;
        }
    }

    static final class Chart {
        String name, cover;
        ArrayList<Song> songs = new ArrayList<>();
    }

    static final class Playlist {
        long id;
        String name, cover, creator;
        long trackCount, playCount;
    }

    // ---------- HTTP ----------
    static String http(String url, String method, String body, String contentType, int timeoutMs) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(timeoutMs);
        c.setReadTimeout(timeoutMs);
        c.setInstanceFollowRedirects(true);
        c.setRequestMethod(method == null ? "GET" : method);
        c.setRequestProperty("User-Agent", UA);
        c.setRequestProperty("Accept", "*/*");
        c.setRequestProperty("Accept-Encoding", "identity");
        if (contentType != null) c.setRequestProperty("Content-Type", contentType);
        if (url.contains("music.163.com")) c.setRequestProperty("Referer", "https://music.163.com/");
        if (url.contains("kuwo.cn")) c.setRequestProperty("Referer", "https://www.kuwo.cn/");
        if (body != null) {
            c.setDoOutput(true);
            try (OutputStream os = c.getOutputStream()) { os.write(body.getBytes("UTF-8")); }
        }
        int code = c.getResponseCode();
        InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
        if (in == null) throw new Exception("HTTP " + code);
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) > 0 && bos.size() < 4_000_000) bos.write(buf, 0, n);
        in.close();
        c.disconnect();
        if (code >= 400) throw new Exception("HTTP " + code);
        return bos.toString("UTF-8");
    }

    static String encode(String s) {
        try { return URLEncoder.encode(s, "UTF-8"); } catch (Exception e) { return s; }
    }

    /** Range 0-0 探测文件大小；0 表示未知/失败 */
    static long probeSize(String url) {
        try {
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(10000);
            c.setReadTimeout(10000);
            c.setRequestProperty("User-Agent", UA);
            c.setRequestProperty("Range", "bytes=0-0");
            c.setRequestProperty("Accept", "*/*");
            int code = c.getResponseCode();
            if (code < 200 || code >= 300) return 0;
            String cr = c.getHeaderField("Content-Range");
            if (cr != null && cr.contains("/")) {
                try { return Long.parseLong(cr.substring(cr.indexOf('/') + 1).trim()); } catch (Exception ignore) {}
            }
            String cl = c.getHeaderField("Content-Length");
            if (cl != null) { try { return Long.parseLong(cl.trim()); } catch (Exception ignore) {} }
            c.getInputStream().close();
            return 1;
        } catch (Exception e) { return 0; }
    }

    static boolean isFullLength(String url, long duration) {
        if (duration < 30) return true;
        long total = probeSize(url);
        return total == 0 || total >= duration * 8000;
    }

    // ---------- 网易云 ----------
    static ArrayList<Song> search(String keyword, int limit) {
        ArrayList<Song> out = new ArrayList<>();
        try {
            String r = http("https://music.163.com/api/cloudsearch/pc?s=" + encode(keyword) + "&type=1&limit=" + limit + "&offset=0", "GET", null, null, 12000);
            JSONObject j = new JSONObject(r);
            JSONArray arr = j.optJSONObject("result") == null ? null : j.optJSONObject("result").optJSONArray("songs");
            if (arr != null) for (int i = 0; i < arr.length(); i++) out.add(parseSong(arr.getJSONObject(i)));
        } catch (Exception ignore) {}
        return out;
    }

    static Chart chart(long playlistId, int limit) {
        Chart chart = new Chart();
        try {
            String body = "id=" + playlistId + "&n=" + limit + "&s=0";
            String r = http("https://music.163.com/api/v6/playlist/detail", "POST", body, "application/x-www-form-urlencoded", 12000);
            JSONObject pl = new JSONObject(r).optJSONObject("playlist");
            if (pl == null) return chart;
            chart.name = pl.optString("name");
            chart.cover = pl.optString("coverImgUrl").replace("http://", "https://");
            JSONArray tracks = pl.optJSONArray("tracks");
            JSONArray ids = pl.optJSONArray("trackIds");
            ArrayList<Song> songs = new ArrayList<>();
            if (tracks != null) for (int i = 0; i < tracks.length(); i++) songs.add(parseSong(tracks.getJSONObject(i)));
            int want = Math.min(limit, ids == null ? 0 : ids.length());
            if (want > songs.size() && ids != null) {
                StringBuilder sb = new StringBuilder("[");
                for (int i = 0; i < want; i++) sb.append(ids.getJSONObject(i).optLong("id")).append(i == want - 1 ? "" : ",");
                sb.append("]");
                String d = http("https://music.163.com/api/song/detail?ids=" + encode(sb.toString()), "GET", null, null, 12000);
                JSONArray dj = new JSONObject(d).optJSONArray("songs");
                if (dj != null && dj.length() > songs.size()) {
                    songs.clear();
                    for (int i = 0; i < dj.length(); i++) songs.add(parseSong(dj.getJSONObject(i)));
                }
            }
            chart.songs.addAll(songs.subList(0, Math.min(limit, songs.size())));
        } catch (Exception ignore) {}
        return chart;
    }

    static ArrayList<Playlist> stylePlaylists(String category, int limit) {
        ArrayList<Playlist> out = new ArrayList<>();
        try {
            String r = http("https://music.163.com/api/playlist/list?cat=" + encode(category) + "&order=hot&offset=0&total=true&limit=" + limit, "GET", null, null, 12000);
            JSONArray arr = new JSONObject(r).optJSONArray("playlists");
            if (arr != null) for (int i = 0; i < arr.length(); i++) {
                JSONObject p = arr.getJSONObject(i);
                Playlist pl = new Playlist();
                pl.id = p.optLong("id");
                pl.name = p.optString("name");
                pl.cover = p.optString("coverImgUrl").replace("http://", "https://");
                pl.trackCount = p.optLong("trackCount");
                pl.playCount = p.optLong("playCount");
                pl.creator = p.optJSONObject("creator") == null ? "网易云音乐" : p.optJSONObject("creator").optString("nickname");
                out.add(pl);
            }
        } catch (Exception ignore) {}
        return out;
    }

    static String lyric(String songId) {
        try {
            String r = http("https://music.163.com/api/song/lyric?id=" + songId + "&lv=-1&kv=-1&tv=-1", "GET", null, null, 10000);
            return new JSONObject(r).optJSONObject("lrc").optString("lyric");
        } catch (Exception e) { return ""; }
    }

    private static Song parseSong(JSONObject raw) {
        Song s = new Song();
        try {
        s.sourceId = String.valueOf(raw.optLong("id"));
        s.id = "ne-" + s.sourceId;
        s.title = raw.optString("name");
        JSONArray ar = raw.optJSONArray("ar");
        if (ar == null) ar = raw.optJSONArray("artists");
        StringBuilder sb = new StringBuilder();
        if (ar != null) for (int i = 0; i < ar.length(); i++) {
            if (sb.length() > 0) sb.append(" / ");
            sb.append(ar.getJSONObject(i).optString("name"));
        }
        s.artist = sb.length() > 0 ? sb.toString() : "未知歌手";
        JSONObject al = raw.optJSONObject("al");
        if (al == null) al = raw.optJSONObject("album");
        if (al != null) {
            s.album = al.optString("name");
            s.cover = al.optString("picUrl").replace("http://", "https://");
        }
        long dt = raw.optLong("dt", 0);
        if (dt == 0) dt = raw.optLong("duration", 0);
        s.duration = dt / 1000;
        s.fee = raw.optInt("fee");
        return s;
        } catch (Exception e) {
            s.id = "ne-" + s.sourceId;
            return s;
        }
    }

    // ---------- 音源解析 ----------
    static String normalize(String s) {
        return s == null ? "" : s.toLowerCase().replaceAll("[^\\u4e00-\\u9fa5a-z0-9]", "");
    }

    static String primaryArtist(String a) {
        if (a == null) return "";
        for (String sep : new String[]{" / ", "/", "&", "、", "，", ","}) {
            int i = a.indexOf(sep);
            if (i > 0) return a.substring(0, i).trim();
        }
        return a.trim();
    }

    static boolean titleArtistOK(Song song, String name, String artist) {
        String tt = normalize(song.title), ta = normalize(primaryArtist(song.artist));
        String ct = normalize(name), ca = normalize(artist);
        if (!(ct.equals(tt) || ct.contains(tt) || tt.contains(ct))) return false;
        if (ta.length() > 0 && !(ca.contains(ta) || ta.contains(ca))) return false;
        String lower = (name + " " + artist).toLowerCase();
        for (String w : new String[]{"伴奏", "ktv", "纯音乐", "铃声", "翻唱", "cover", "dj", "remix", "现场", "live", "片段", "试听", "加速", "降调"}) {
            if (lower.contains(w) && !song.title.toLowerCase().contains(w)) return false;
        }
        return true;
    }

    static String resolveNXKuwo(Song song) {
        try {
            String kw = song.title + " " + primaryArtist(song.artist);
            String url = "https://search.kuwo.cn/r.s?all=" + encode(kw) + "&ft=music&itemset=web_2013&client=kt&pn=0&rn=12&rformat=json&encoding=utf8&strategy=2012&ver=mbox&vipver=1&show_copyright_off=1&isbang=1&pcjson=1";
            String text = http(url, "GET", null, null, 10000);
            JSONObject j;
            try { j = new JSONObject(text); } catch (Exception e) { j = new JSONObject(text.replace("'", "\"")); }
            JSONArray arr = j.optJSONArray("abslist");
            if (arr == null) return null;
            String bestRid = null;
            int bestScore = -1;
            for (int i = 0; i < arr.length(); i++) {
                JSONObject it = arr.getJSONObject(i);
                String title = it.optString("SONGNAME"), artist = it.optString("ARTIST").replace("&", " & ");
                if (!titleArtistOK(song, title, primaryArtist(artist))) continue;
                int score = normalize(title).equals(normalize(song.title)) ? 100 : 60;
                long dur = it.optLong("DURATION");
                if (song.duration > 0 && dur > 0 && Math.abs(dur - song.duration) <= 5) score += 30;
                if (score > bestScore) { bestScore = score; bestRid = String.valueOf(it.optLong("MUSICRID")).replace("MUSIC_", ""); }
            }
            if (bestRid == null) return null;
            for (String level : new String[]{"higher", "standard", "exhigh", "lossless"}) {
                String u = "http://music.nxinxz.com/kw.php?id=" + bestRid + "&level=" + level + "&type=mp3";
                long size = probeSize(u);
                if (size == 0) continue;
                if (song.duration > 30 && size < song.duration * 8000) continue;
                return u;
            }
        } catch (Exception ignore) {}
        return null;
    }

    static String resolveVkeysQQ(Song song) {
        try {
            String u = "https://api.vkeys.cn/v2/music/tencent?word=" + encode(song.title + " " + primaryArtist(song.artist)) + "&choose=1&quality=8";
            JSONObject j = new JSONObject(http(u, "GET", null, null, 8000));
            if (j.optInt("code") != 200) return null;
            Object data = j.opt("data");
            JSONObject item = data instanceof JSONArray ? ((JSONArray) data).getJSONObject(0) : (JSONObject) data;
            if (item == null || item.optString("quality").contains("试听")) return null;
            if (!titleArtistOK(song, item.optString("song"), item.optString("singer"))) return null;
            String url = item.optString("url");
            if (url.isEmpty() || url.contains("/RS02")) return null;
            return url.replace("http://", "https://");
        } catch (Exception ignore) {}
        return null;
    }

    static String gd(String params) {
        try {
            String r = http("https://music-api.gdstudio.xyz/api.php?" + params, "GET", null, null, 6000);
            return new JSONObject(r).optJSONObject("data") != null ? r : r;
        } catch (Exception e) { return null; }
    }

    static String resolveGDJoox(Song song) {
        try {
            String q = song.title + " " + primaryArtist(song.artist);
            String r = http("https://music-api.gdstudio.xyz/api.php?types=search&source=joox&name=" + encode(q) + "&count=10&pages=1", "GET", null, null, 6000);
            Object raw = new JSONObject(r).opt("data");
            JSONArray arr = raw instanceof JSONArray ? (JSONArray) raw : null;
            if (arr == null) return null;
            String best = null;
            int bestScore = -1;
            for (int i = 0; i < arr.length(); i++) {
                JSONObject it = arr.getJSONObject(i);
                JSONArray ar = it.optJSONArray("artist");
                StringBuilder sb = new StringBuilder();
                if (ar != null) for (int k = 0; k < ar.length(); k++) sb.append(ar.getString(k)).append("/");
                if (!titleArtistOK(song, it.optString("name"), sb.toString())) continue;
                int score = normalize(it.optString("name")).equals(normalize(song.title)) ? 100 : 60;
                if (score > bestScore) { bestScore = score; best = it.optString("id"); }
            }
            if (best == null) return null;
            for (String br : new String[]{"320", "128"}) {
                String u = "https://music-api.gdstudio.xyz/api.php?types=url&source=joox&id=" + encode(best) + "&br=" + br;
                String r2 = http(u, "GET", null, null, 6000);
                JSONObject j2 = new JSONObject(r2);
                Object d2 = j2.opt("data");
                String url = d2 instanceof JSONObject ? ((JSONObject) d2).optString("url") : j2.optString("url");
                if (!url.isEmpty() && !"null".equals(url)) return url.replace("http://", "https://");
            }
        } catch (Exception ignore) {}
        return null;
    }

    static String resolveGDNetease(Song song) {
        try {
            for (String br : new String[]{"320", "128"}) {
                String u = "https://music-api.gdstudio.xyz/api.php?types=url&source=netease&id=" + song.sourceId + "&br=" + br;
                String r = http(u, "GET", null, null, 6000);
                JSONObject j = new JSONObject(r);
                Object d = j.opt("data");
                String url = d instanceof JSONObject ? ((JSONObject) d).optString("url") : j.optString("url");
                if (!url.isEmpty() && !"null".equals(url)) return url.replace("http://", "https://");
            }
        } catch (Exception ignore) {}
        return null;
    }

    /** 并发竞速：星海酷我 / 落月QQ / GD JOOX / GD 网易云，先拿到完整原版的胜出；失败再依次兜底 */
    static String resolve(final Song song) {
        ArrayList<Future<String>> tasks = new ArrayList<>();
        tasks.add(POOL.submit(() -> resolveNXKuwo(song)));
        tasks.add(POOL.submit(() -> resolveVkeysQQ(song)));
        tasks.add(POOL.submit(() -> resolveGDJoox(song)));
        tasks.add(POOL.submit(() -> resolveGDNetease(song)));
        long deadline = System.currentTimeMillis() + 12000;
        ArrayList<String> results = new ArrayList<>();
        for (Future<String> f : tasks) {
            try {
                long wait = Math.max(1, deadline - System.currentTimeMillis());
                String u = f.get(wait, TimeUnit.MILLISECONDS);
                if (u != null && isFullLength(u, song.duration)) return u;
                if (u != null) results.add(u);
            } catch (Exception ignore) {}
        }
        for (String u : results) if (isFullLength(u, song.duration)) return u;
        return null;
    }

    /** 下载到本地：返回保存路径或抛异常 */
    static java.io.File download(String url, String fileName) throws Exception {
        java.io.File dir;
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            dir = new java.io.File(android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_MUSIC), "豆豆音乐");
        } else {
            dir = new java.io.File(android.os.Environment.getExternalStorageDirectory(), "Music/豆豆音乐");
        }
        //noinspection ResultOfMethodCallIgnored
        dir.mkdirs();
        java.io.File f = new java.io.File(dir, fileName.replaceAll("[\\\\/:*?\"<>|]", "_"));
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(30000);
        c.setRequestProperty("User-Agent", UA);
        c.setRequestProperty("Accept", "*/*");
        try (InputStream in = c.getInputStream(); OutputStream out = new java.io.FileOutputStream(f)) {
            byte[] buf = new byte[65536];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        }
        if (f.length() < 100000) { //noinspection ResultOfMethodCallIgnored
            f.delete(); throw new Exception("音频过短");
        }
        // 让系统媒体库收录
        android.content.Intent scan = new android.content.Intent(android.content.Intent.ACTION_MEDIA_SCANNER_SCAN_FILE);
        scan.setData(android.net.Uri.fromFile(f));
        android.content.Context ctx = App.context();
        if (ctx != null) ctx.sendBroadcast(scan);
        return f;
    }
}
