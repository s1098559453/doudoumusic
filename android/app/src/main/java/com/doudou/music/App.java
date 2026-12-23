package com.doudou.music;

import android.app.Application;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Handler;
import android.os.Looper;
import android.util.LruCache;
import android.widget.ImageView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** 全局上下文 */
public class App extends Application {
    private static Context ctx;
    static Context context() { return ctx; }
    @Override public void onCreate() { super.onCreate(); ctx = getApplicationContext(); }
}

/** 收藏 / 最近播放 / 歌单，SharedPreferences 持久化 */
final class Store {
    static final class UserPlaylist {
        String id, name;
        ArrayList<Api.Song> songs = new ArrayList<>();
    }
    private static SharedPreferences prefs() {
        return App.context().getSharedPreferences("doudou", Context.MODE_PRIVATE);
    }
    static ArrayList<Api.Song> favorites, recent;
    static ArrayList<UserPlaylist> playlists = new ArrayList<>();
    private static final Map<String, Integer> ids = new HashMap<>();

    static void load() {
        favorites = loadSongs("favorites");
        recent = loadSongs("recent");
        playlists.clear();
        try {
            JSONArray arr = new JSONArray(prefs().getString("playlists", "[]"));
            for (int i = 0; i < arr.length(); i++) {
                JSONObject o = arr.getJSONObject(i);
                UserPlaylist pl = new UserPlaylist();
                pl.id = o.optString("id"); pl.name = o.optString("name");
                JSONArray s = o.optJSONArray("songs");
                if (s != null) for (int k = 0; k < s.length(); k++) pl.songs.add(Api.Song.fromJson(s.getJSONObject(k)));
                playlists.add(pl);
            }
        } catch (Exception ignore) {}
    }

    private static ArrayList<Api.Song> loadSongs(String key) {
        ArrayList<Api.Song> out = new ArrayList<>();
        try {
            JSONArray arr = new JSONArray(prefs().getString(key, "[]"));
            for (int i = 0; i < arr.length(); i++) out.add(Api.Song.fromJson(arr.getJSONObject(i)));
        } catch (Exception ignore) {}
        return out;
    }

    private static void saveSongs(String key, ArrayList<Api.Song> list) {
        JSONArray arr = new JSONArray();
        for (Api.Song s : list) arr.put(s.toJson());
        prefs().edit().putString(key, arr.toString()).apply();
    }

    static void savePlaylists() {
        JSONArray arr = new JSONArray();
        for (UserPlaylist p : playlists) {
            JSONObject o = new JSONObject();
            try {
                o.put("id", p.id).put("name", p.name);
                JSONArray s = new JSONArray();
                for (Api.Song song : p.songs) s.put(song.toJson());
                o.put("songs", s);
            } catch (Exception ignore) {}
            arr.put(o);
        }
        prefs().edit().putString("playlists", arr.toString()).apply();
    }

    static boolean isFavorite(Api.Song s) {
        for (Api.Song f : favorites) if (f.id.equals(s.id)) return true;
        return false;
    }

    static void toggleFavorite(Api.Song s) {
        if (isFavorite(s)) {
            for (int i = favorites.size() - 1; i >= 0; i--) if (favorites.get(i).id.equals(s.id)) favorites.remove(i);
        } else favorites.add(0, s);
        saveSongs("favorites", favorites);
    }

    static void addRecent(Api.Song s) {
        for (int i = recent.size() - 1; i >= 0; i--) if (recent.get(i).id.equals(s.id)) recent.remove(i);
        recent.add(0, s);
        while (recent.size() > 100) recent.remove(recent.size() - 1);
        saveSongs("recent", recent);
    }

    static UserPlaylist createPlaylist(String name, Api.Song song) {
        UserPlaylist pl = new UserPlaylist();
        pl.id = "pl-" + System.currentTimeMillis();
        pl.name = name;
        if (song != null) pl.songs.add(song);
        playlists.add(0, pl);
        savePlaylists();
        return pl;
    }

    static void addToPlaylist(UserPlaylist pl, Api.Song song) {
        for (Api.Song s : pl.songs) if (s.id.equals(song.id)) return;
        pl.songs.add(song);
        savePlaylists();
    }
}

/** 极简图片加载：内存缓存 + 后台线程 */
final class ImageLoader {
    private static final LruCache<String, Bitmap> CACHE = new LruCache<String, Bitmap>(16 * 1024 * 1024) {
        @Override protected int sizeOf(String k, Bitmap v) { return v.getByteCount(); }
    };
    private static final ExecutorService POOL = Executors.newFixedThreadPool(3);
    private static final Handler H = new Handler(Looper.getMainLooper());

    static void load(String url, ImageView view) {
        view.setTag(url);
        view.setImageResource(R.mipmap.ic_launcher);
        if (url == null || url.isEmpty()) return;
        Bitmap b = CACHE.get(url);
        if (b != null) { view.setImageBitmap(b); return; }
        POOL.execute(() -> {
            try {
                HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
                c.setConnectTimeout(8000); c.setReadTimeout(8000);
                c.setRequestProperty("User-Agent", Api.UA);
                try (InputStream in = c.getInputStream()) {
                    Bitmap bmp = BitmapFactory.decodeStream(in);
                    if (bmp != null) {
                        CACHE.put(url, bmp);
                        H.post(() -> { if (url.equals(view.getTag())) view.setImageBitmap(bmp); });
                    }
                }
            } catch (Exception ignore) {}
        });
    }
}
