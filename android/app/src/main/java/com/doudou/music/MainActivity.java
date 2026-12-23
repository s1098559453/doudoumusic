package com.doudou.music;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.Locale;

/**
 * 单 Activity 实现：手机 / Android TV 共用，TV 模式放大字体与焦点。
 * 页面：首页（热歌 + 风格推荐）/ 榜单 / 搜索 / 我的；歌单类列表带数字序号。
 */
public class MainActivity extends Activity {
    private static final int BG = Color.rgb(10, 9, 24);
    private static final int CARD = Color.argb(28, 255, 255, 255);
    private static final int TEXT = Color.WHITE;
    private static final int SUB = Color.argb(150, 255, 255, 255);
    private static final int ACCENT = Color.rgb(155, 108, 255);
    private static final int ACCENT2 = Color.rgb(255, 111, 181);
    private static final int ACCENT3 = Color.rgb(79, 216, 255);

    private final Handler main = new Handler(Looper.getMainLooper());
    private boolean tv;
    private float s;
    private LinearLayout root, content, tabsRow;
    private TextView pTitle, pArtist, pCur, pDur;
    private ImageView pCover;
    private Button pPlay;
    private SeekBar pSeek;
    private String page = "home";
    private String subPage = "";
    private final ArrayList<Api.Song> hot = new ArrayList<>();
    private final ArrayList<Api.Playlist> styleLists = new ArrayList<>();
    private final ArrayList<Api.Song> chartSongs = new ArrayList<>();
    private final ArrayList<Api.Song> searchResults = new ArrayList<>();
    private final ArrayList<Api.Song> subSongs = new ArrayList<>();
    private String styleCategory = "伤感";
    private String chartName = "";
    private long chartId = 3778678;
    private String subTitle = "";
    private boolean seeking;

    private static final String[] STYLES = {"伤感", "愉快", "DJ", "摇滚", "民谣", "治愈", "电子", "说唱", "轻音乐", "怀旧", "古风", "放松", "运动", "校园", "爵士"};
    private static final String[][] CHARTS = {{"3778678", "热歌榜"}, {"3779629", "新歌榜"}, {"19723756", "飙升榜"}, {"2884035", "原创榜"}};

    private int dp(float v) { return (int) (v * s * getResources().getDisplayMetrics().density); }

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        tv = BuildConfig.TV_MODE || (getResources().getConfiguration().uiMode & Configuration.UI_MODE_TYPE_MASK) == Configuration.UI_MODE_TYPE_TELEVISION;
        s = tv ? 1.6f : 1f;
        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);
        Store.load();
        buildUI();
        PlayerService.onChange = this::renderPlayer;
        PlayerService.onProgress = this::renderProgress;
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 1);
        }
        loadHome();
        renderAll();
    }

    // ---------- UI 构建 ----------
    private GradientDrawable round(int color, float radius) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(dp(radius));
        return d;
    }

    private TextView text(String t, float size, int color, boolean bold) {
        TextView v = new TextView(this);
        v.setText(t);
        v.setTextSize(size * s);
        v.setTextColor(color);
        if (bold) v.setTypeface(null, android.graphics.Typeface.BOLD);
        return v;
    }

    private Button btn(String t, float size) {
        Button b = new Button(this);
        b.setText(t);
        b.setTextSize(size * s);
        b.setTextColor(TEXT);
        b.setAllCaps(false);
        b.setBackground(round(CARD, 20));
        b.setPadding(dp(12), dp(4), dp(12), dp(4));
        b.setMinHeight(dp(34));
        b.setMinimumHeight(dp(34));
        if (tv) b.setFocusable(true);
        return b;
    }

    private ImageView cover(float sizeDp) {
        ImageView iv = new ImageView(this);
        iv.setLayoutParams(new LinearLayout.LayoutParams(dp(sizeDp), dp(sizeDp)));
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        iv.setBackground(round(ACCENT, 8));
        iv.setClipToOutline(true);
        return iv;
    }

    private LinearLayout row() {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.HORIZONTAL);
        l.setGravity(Gravity.CENTER_VERTICAL);
        return l;
    }

    private void buildUI() {
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(BG);
        root.setPadding(dp(12), dp(8), dp(12), dp(8));

        // 顶栏
        LinearLayout header = row();
        header.addView(text("豆豆音乐", 22, TEXT, true), new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        View space = new View(this);
        header.addView(space, new LinearLayout.LayoutParams(0, 1, 1));
        EditText search = new EditText(this);
        search.setSingleLine(true);
        search.setHint("搜索歌曲、歌手");
        search.setHintTextColor(SUB);
        search.setTextColor(TEXT);
        search.setTextSize(13 * s);
        search.setInputType(InputType.TYPE_CLASS_TEXT);
        search.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        search.setBackground(round(CARD, 18));
        search.setPadding(dp(14), dp(4), dp(14), dp(4));
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(dp(tv ? 360 : 220), dp(36));
        header.addView(search, slp);
        search.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEARCH || (event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER)) {
                String q = search.getText().toString().trim();
                if (!q.isEmpty()) doSearch(q);
                return true;
            }
            return false;
        });
        root.addView(header, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        // 页签
        tabsRow = new LinearLayout(this);
        tabsRow.setOrientation(LinearLayout.HORIZONTAL);
        tabsRow.setPadding(0, dp(8), 0, dp(8));
        String[] names = {"首页", "榜单", "搜索", "我的"};
        String[] keys = {"home", "charts", "search", "library"};
        for (int i = 0; i < names.length; i++) {
            final String k = keys[i];
            Button b = btn(names[i], 13);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.setMargins(0, 0, dp(8), 0);
            tabsRow.addView(b, lp);
            b.setTag(k);
            b.setOnClickListener(v -> { page = k; subPage = ""; renderAll(); if ("charts".equals(k) && chartSongs.isEmpty()) loadChart(chartId); });
        }
        root.addView(tabsRow, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        // 内容
        ScrollView scroll = new ScrollView(this);
        scroll.setVerticalScrollBarEnabled(false);
        content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        scroll.addView(content, new ScrollView.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        root.addView(scroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1));

        // 底部播放条
        LinearLayout player = row();
        player.setPadding(dp(8), dp(8), dp(8), dp(8));
        player.setBackground(round(CARD, 16));
        pCover = cover(48);
        player.addView(pCover);
        LinearLayout info = new LinearLayout(this);
        info.setOrientation(LinearLayout.VERTICAL);
        info.setPadding(dp(10), 0, dp(10), 0);
        pTitle = text("未播放", 14, TEXT, true);
        pArtist = text("选择一首歌开始", 11, SUB, false);
        info.addView(pTitle);
        info.addView(pArtist);
        player.addView(info, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        pPlay = btn("▶", 14);
        player.addView(pPlay, new LinearLayout.LayoutParams(dp(44), dp(44)));
        pPlay.setOnClickListener(v -> PlayerService.toggle());
        Button next = btn("⏭", 14);
        player.addView(next, new LinearLayout.LayoutParams(dp(44), dp(44)));
        LinearLayout.LayoutParams nlp = (LinearLayout.LayoutParams) next.getLayoutParams();
        nlp.setMargins(dp(6), 0, 0, 0);
        next.setOnClickListener(v -> PlayerService.next());
        root.addView(player, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        LinearLayout progress = row();
        pCur = text("0:00", 10, SUB, false);
        pDur = text("0:00", 10, SUB, false);
        pSeek = new SeekBar(this);
        pSeek.setMax(1000);
        pSeek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar sb, int p, boolean fromUser) {}
            @Override public void onStartTrackingTouch(SeekBar sb) { seeking = true; }
            @Override public void onStopTrackingTouch(SeekBar sb) {
                seeking = false;
                int d = PlayerService.duration();
                if (d > 0 && PlayerService.instance != null && PlayerService.instance.player != null) {
                    PlayerService.instance.player.seekTo((int) (d * (sb.getProgress() / 1000f)));
                }
            }
        });
        progress.addView(pCur);
        progress.addView(pSeek, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        progress.addView(pDur);
        root.addView(progress, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        setContentView(root);
    }

    // ---------- 渲染 ----------
    private void renderAll() {
        for (int i = 0; i < tabsRow.getChildCount(); i++) {
            View v = tabsRow.getChildAt(i);
            boolean active = page.equals(v.getTag()) && subPage.isEmpty();
            v.setBackground(round(active ? Color.WHITE : CARD, 20));
            if (v instanceof TextView) ((TextView) v).setTextColor(active ? BG : TEXT);
        }
        content.removeAllViews();
        if (!subPage.isEmpty()) renderSubPage();
        else if ("home".equals(page)) renderHome();
        else if ("charts".equals(page)) renderCharts();
        else if ("search".equals(page)) renderSearch();
        else renderLibrary();
        renderPlayer();
    }

    private void title(String t, String sub) {
        LinearLayout h = row();
        h.setPadding(0, dp(10), 0, dp(8));
        h.addView(text(t, 18, TEXT, true));
        if (sub != null) {
            TextView s2 = text("  " + sub, 11, SUB, false);
            h.addView(s2);
        }
        content.addView(h);
    }

    private void empty(String t) {
        TextView v = text(t, 12, SUB, false);
        v.setGravity(Gravity.CENTER);
        v.setPadding(0, dp(30), 0, dp(30));
        content.addView(v);
    }

    private void songRow(final Api.Song song, final int rank, final ArrayList<Api.Song> queue) {
        LinearLayout l = row();
        l.setPadding(dp(4), dp(6), dp(4), dp(6));
        l.setBackground(round(Color.TRANSPARENT, 10));
        if (rank > 0) {
            TextView num = text(String.valueOf(rank), 14, rank <= 3 ? ACCENT2 : SUB, true);
            num.setGravity(Gravity.CENTER);
            l.addView(num, new LinearLayout.LayoutParams(dp(28), ViewGroup.LayoutParams.WRAP_CONTENT));
        }
        ImageView iv = cover(42);
        ImageLoader.load(song.cover, iv);
        l.addView(iv);
        LinearLayout meta = new LinearLayout(this);
        meta.setOrientation(LinearLayout.VERTICAL);
        meta.setPadding(dp(10), 0, dp(6), 0);
        TextView t = text((song.fee == 1 || song.fee == 4 ? "VIP " : "") + song.title, 14, TEXT, true);
        t.setSingleLine(true);
        t.setEllipsize(android.text.TextUtils.TruncateAt.END);
        meta.addView(t);
        TextView a = text(song.artist + " · " + fmt(song.duration), 11, SUB, false);
        a.setSingleLine(true);
        a.setEllipsize(android.text.TextUtils.TruncateAt.END);
        meta.addView(a);
        l.addView(meta, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        String fav = Store.isFavorite(song) ? "♥" : "♡";
        Button favB = btn(fav, 14);
        favB.setOnClickListener(v -> { Store.toggleFavorite(song); renderAll(); toast(Store.isFavorite(song) ? "已收藏" : "已取消收藏"); });
        l.addView(favB, new LinearLayout.LayoutParams(dp(36), dp(36)));
        Button addB = btn("＋", 14);
        addB.setOnClickListener(v -> showAddToPlaylist(song));
        l.addView(addB, new LinearLayout.LayoutParams(dp(36), dp(36)));
        Button dlB = btn("⬇", 14);
        dlB.setOnClickListener(v -> download(song));
        LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(dp(36), dp(36));
        dlp.setMargins(dp(4), 0, 0, 0);
        l.addView(dlB, dlp);
        if (tv) {
            l.setFocusable(true);
            l.setOnFocusChangeListener((v, has) -> v.setBackground(round(has ? Color.argb(60, 255, 255, 255) : Color.TRANSPARENT, 10)));
        }
        l.setOnClickListener(v -> { PlayerService.play(song, queue); renderAll(); });
        content.addView(l, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
    }

    private static String fmt(long sec) {
        long t = Math.max(0, sec);
        return t / 60 + ":" + String.format(Locale.US, "%02d", t % 60);
    }

    private void renderHome() {
        title("热歌推荐", "热歌榜 Top 12");
        if (hot.isEmpty()) empty("正在加载热歌…");
        else for (int i = 0; i < hot.size(); i++) songRow(hot.get(i), i + 1, hot);

        title("风格推荐", "点分类切换歌单");
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(this);
        chips.setOrientation(LinearLayout.HORIZONTAL);
        for (final String st : STYLES) {
            Button b = btn(st, 12);
            boolean active = st.equals(styleCategory);
            b.setBackground(round(active ? Color.WHITE : CARD, 18));
            b.setTextColor(active ? BG : TEXT);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.setMargins(0, 0, dp(8), 0);
            chips.addView(b, lp);
            b.setOnClickListener(v -> { styleCategory = st; styleLists.clear(); renderAll(); loadStyle(); });
        }
        hs.addView(chips);
        content.addView(hs, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        if (styleLists.isEmpty()) empty("正在加载风格歌单…");
        else for (final Api.Playlist pl : styleLists) {
            LinearLayout l = row();
            l.setPadding(dp(4), dp(6), dp(4), dp(6));
            ImageView iv = cover(56);
            ImageLoader.load(pl.cover, iv);
            l.addView(iv);
            LinearLayout meta = new LinearLayout(this);
            meta.setOrientation(LinearLayout.VERTICAL);
            meta.setPadding(dp(10), 0, 0, 0);
            meta.addView(text(pl.name, 14, TEXT, true));
            meta.addView(text(pl.creator + " · " + pl.trackCount + " 首", 11, SUB, false));
            l.addView(meta, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
            if (tv) {
                l.setFocusable(true);
                l.setOnFocusChangeListener((v, has) -> v.setBackground(round(has ? Color.argb(60, 255, 255, 255) : Color.TRANSPARENT, 10)));
            }
            l.setOnClickListener(v -> openSub("风格歌单 · " + pl.name, pl.id, 50));
            content.addView(l, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        }
    }

    private void renderCharts() {
        title("排行榜", "实时更新 · 网易云榜单");
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout cards = new LinearLayout(this);
        cards.setOrientation(LinearLayout.HORIZONTAL);
        for (final String[] ch : CHARTS) {
            Button b = btn(ch[1] + (chartName.equals(ch[1]) ? " ✓" : ""), 13);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.setMargins(0, 0, dp(8), 0);
            cards.addView(b, lp);
            b.setOnClickListener(v -> { chartId = Long.parseLong(ch[0]); chartName = ch[1]; chartSongs.clear(); renderAll(); loadChart(chartId); });
        }
        hs.addView(cards);
        content.addView(hs, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        if (chartSongs.isEmpty()) empty("正在加载榜单…");
        else for (int i = 0; i < chartSongs.size(); i++) songRow(chartSongs.get(i), i + 1, chartSongs);
    }

    private void renderSearch() {
        title("搜索", "输入歌名或歌手后回车");
        if (searchResults.isEmpty()) empty("暂无搜索结果");
        else for (int i = 0; i < searchResults.size(); i++) songRow(searchResults.get(i), i + 1, searchResults);
    }

    private void renderLibrary() {
        title("我的音乐", "收藏 " + Store.favorites.size() + " · 歌单 " + Store.playlists.size() + " · 最近 " + Store.recent.size());
        Button newPl = btn("＋ 新建歌单", 12);
        newPl.setOnClickListener(v -> showNewPlaylistDialog());
        content.addView(newPl, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        title("我的收藏", null);
        if (Store.favorites.isEmpty()) empty("还没有收藏歌曲");
        else for (int i = 0; i < Store.favorites.size(); i++) songRow(Store.favorites.get(i), i + 1, Store.favorites);

        title("我的歌单", null);
        if (Store.playlists.isEmpty()) empty("还没有歌单");
        else for (final Store.UserPlaylist pl : Store.playlists) {
            LinearLayout l = row();
            l.setPadding(dp(4), dp(6), dp(4), dp(6));
            l.addView(text(pl.name, 14, TEXT, true));
            l.addView(text("  " + pl.songs.size() + " 首", 11, SUB, false));
            View sp = new View(this);
            l.addView(sp, new LinearLayout.LayoutParams(0, 1, 1));
            Button open = btn("打开", 12);
            l.addView(open);
            if (tv) {
                l.setFocusable(true);
                l.setOnFocusChangeListener((v, has) -> v.setBackground(round(has ? Color.argb(60, 255, 255, 255) : Color.TRANSPARENT, 10)));
            }
            l.setOnClickListener(v -> openUserPlaylist(pl));
            content.addView(l, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        }

        title("最近播放", null);
        if (Store.recent.isEmpty()) empty("还没有播放记录");
        else for (int i = 0; i < Store.recent.size(); i++) songRow(Store.recent.get(i), i + 1, Store.recent);
    }

    private String userPlaylistId = "";

    private void openUserPlaylist(Store.UserPlaylist pl) {
        subPage = "userPlaylist";
        userPlaylistId = pl.id;
        subSongs.clear();
        subSongs.addAll(pl.songs);
        subTitle = pl.name;
        renderAll();
    }

    private void renderSubPage() {
        LinearLayout h = row();
        Button back = btn("‹ 返回", 13);
        h.addView(back);
        back.setOnClickListener(v -> { subPage = ""; renderAll(); });
        TextView t = text("  " + subTitle, 17, TEXT, true);
        t.setSingleLine(true);
        t.setEllipsize(android.text.TextUtils.TruncateAt.END);
        h.addView(t, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
        content.addView(h, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        if (subSongs.isEmpty()) { empty("正在加载歌曲…" + ("userPlaylist".equals(subPage) ? "" : "")); return; }
        Button all = btn("▶ 播放全部", 12);
        LinearLayout.LayoutParams alp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        alp.setMargins(0, dp(6), 0, dp(6));
        content.addView(all, alp);
        all.setOnClickListener(v -> { PlayerService.play(subSongs.get(0), subSongs); renderAll(); });
        for (int i = 0; i < subSongs.size(); i++) {
            final int idx = i;
            songRow(subSongs.get(i), i + 1, subSongs);
        }
    }

    private void openSub(final String title, final long playlistId, final int limit) {
        subPage = "netease";
        subTitle = title;
        subSongs.clear();
        renderAll();
        new Thread(() -> {
            final Api.Chart c = Api.chart(playlistId, limit);
            main.post(() -> { subSongs.clear(); subSongs.addAll(c.songs); renderAll(); });
        }).start();
    }

    private void renderPlayer() {
        Api.Song song = PlayerService.index >= 0 && PlayerService.index < PlayerService.queue.size() ? PlayerService.queue.get(PlayerService.index) : null;
        if (song == null) { pTitle.setText("未播放"); pArtist.setText("选择一首歌开始"); return; }
        pTitle.setText(song.title);
        pArtist.setText(PlayerService.notice.isEmpty() ? song.artist : PlayerService.notice);
        ImageLoader.load(song.cover, pCover);
        pPlay.setText(PlayerService.playing ? "⏸" : "▶");
        renderProgress();
    }

    private void renderProgress() {
        if (seeking) return;
        int d = PlayerService.duration(), p = PlayerService.position();
        pCur.setText(fmt(p / 1000));
        pDur.setText(fmt(d / 1000));
        if (d > 0) pSeek.setProgress((int) (p * 1000L / d));
    }

    private void toast(String t) { Toast.makeText(this, t, Toast.LENGTH_SHORT).show(); }

    // ---------- 数据 ----------
    private void loadHome() {
        new Thread(() -> {
            final ArrayList<Api.Song> h = Api.chart(3778678, 12).songs;
            final ArrayList<Api.Playlist> st = Api.stylePlaylists(styleCategory.equals("愉快") ? "快乐" : styleCategory.equals("DJ") ? "舞曲" : styleCategory, 12);
            main.post(() -> { hot.clear(); hot.addAll(h); styleLists.clear(); styleLists.addAll(st); if ("home".equals(page)) renderAll(); });
        }).start();
    }

    private void loadStyle() {
        new Thread(() -> {
            final ArrayList<Api.Playlist> st = Api.stylePlaylists(styleCategory.equals("愉快") ? "快乐" : styleCategory.equals("DJ") ? "舞曲" : styleCategory, 12);
            main.post(() -> { styleLists.clear(); styleLists.addAll(st); if ("home".equals(page)) renderAll(); });
        }).start();
    }

    private void loadChart(final long id) {
        new Thread(() -> {
            final Api.Chart c = Api.chart(id, 100);
            main.post(() -> { chartSongs.clear(); chartSongs.addAll(c.songs); if (chartName.isEmpty()) chartName = c.name; if ("charts".equals(page)) renderAll(); });
        }).start();
    }

    private void doSearch(final String q) {
        page = "search";
        searchResults.clear();
        renderAll();
        new Thread(() -> {
            final ArrayList<Api.Song> r = Api.search(q, 30);
            main.post(() -> { searchResults.clear(); searchResults.addAll(r); if ("search".equals(page)) renderAll(); });
        }).start();
    }

    private void showAddToPlaylist(final Api.Song song) {
        ArrayList<String> items = new ArrayList<>();
        items.add("＋ 新建歌单");
        for (Store.UserPlaylist pl : Store.playlists) items.add(pl.name + "（" + pl.songs.size() + "）");
        new AlertDialog.Builder(this)
                .setTitle("添加到歌单")
                .setItems(items.toArray(new String[0]), (d, which) -> {
                    if (which == 0) showNewPlaylistDialog(song);
                    else { Store.addToPlaylist(Store.playlists.get(which - 1), song); toast("已加入歌单"); }
                })
                .setNegativeButton("取消", null)
                .show();
    }

    private void showNewPlaylistDialog() { showNewPlaylistDialog(null); }

    private void showNewPlaylistDialog(final Api.Song song) {
        EditText input = new EditText(this);
        input.setHint("歌单名称");
        input.setTextColor(TEXT);
        input.setHintTextColor(SUB);
        LinearLayout wrap = new LinearLayout(this);
        wrap.setPadding(dp(16), dp(8), dp(16), dp(8));
        wrap.addView(input);
        new AlertDialog.Builder(this)
                .setTitle(song == null ? "新建歌单" : "新建歌单并加入")
                .setView(wrap)
                .setPositiveButton("创建", (d, w) -> {
                    String name = input.getText().toString().trim();
                    if (name.isEmpty()) name = "我的歌单";
                    Store.createPlaylist(name, song);
                    toast("已创建：" + name);
                    renderAll();
                })
                .setNegativeButton("取消", null)
                .show();
    }

    private void download(final Api.Song song) {
        toast("正在解析《" + song.title + "》…");
        new Thread(() -> {
            String url = Api.resolve(song);
            if (url == null) { main.post(() -> toast("《" + song.title + "》没有原版音频，下载失败")); return; }
            try {
                java.io.File f = Api.download(url, song.artist + " - " + song.title + ".mp3");
                main.post(() -> toast("已下载：" + f.getName()));
            } catch (final Exception e) {
                main.post(() -> toast("下载失败：" + e.getMessage()));
            }
        }).start();
    }

    @Override public void onBackPressed() {
        if (!subPage.isEmpty()) { subPage = ""; renderAll(); return; }
        super.onBackPressed();
    }
}
