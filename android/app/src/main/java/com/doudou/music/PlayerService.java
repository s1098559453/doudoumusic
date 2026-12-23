package com.doudou.music;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import java.util.ArrayList;

/**
 * 后台播放服务：MediaPlayer + MediaSession（锁屏 / 蓝牙 / 耳机线控 / 通知栏）+ 前台通知。
 * Android 5.0+ 可用。
 */
public class PlayerService extends Service {
    static PlayerService instance;
    static ArrayList<Api.Song> queue = new ArrayList<>();
    static int index = -1;
    static boolean playing;
    static String notice = "";
    static Runnable onChange;
    static Runnable onProgress;

    MediaPlayer player;
    private MediaSession session;
    private PowerManager.WakeLock wakeLock;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private Api.Song loading;
    private int resolveToken = 0;

    private final Runnable progressTick = new Runnable() {
        @Override public void run() {
            if (onProgress != null) onProgress.run();
            if (player != null && playing) {
                updatePlaybackState();
                handler.postDelayed(this, 1000);
            }
        }
    };

    @Override public void onCreate() {
        super.onCreate();
        instance = this;
        PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "doudou:music");
        session = new MediaSession(this, "DouDouMusic");
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { toggle(); }
            @Override public void onPause() { toggle(); }
            @Override public void onSkipToNext() { next(); }
            @Override public void onSkipToPrevious() { prev(); }
            @Override public void onSeekTo(long pos) { if (player != null) player.seekTo((int) pos); }
        });
        session.setActive(true);
        createChannel();
    }

    @Override public IBinder onBind(Intent intent) { return null; }

    private void createChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel ch = new NotificationChannel("doudou_play", "豆豆音乐播放", NotificationManager.IMPORTANCE_LOW);
            ch.setShowBadge(false);
            ((NotificationManager) getSystemService(NOTIFICATION_SERVICE)).createNotificationChannel(ch);
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && intent.getAction() != null) {
            String a = intent.getAction();
            if ("toggle".equals(a)) toggle();
            else if ("next".equals(a)) next();
            else if ("prev".equals(a)) prev();
            else if ("stop".equals(a)) { stopSelf(); return START_NOT_STICKY; }
        }
        return START_STICKY;
    }

    static void play(Api.Song song, ArrayList<Api.Song> list) {
        queue = new ArrayList<>(list == null || list.isEmpty() ? new ArrayList<>() : list);
        if (queue.isEmpty()) queue.add(song);
        index = 0;
        for (int i = 0; i < queue.size(); i++) if (queue.get(i).id.equals(song.id)) { index = i; break; }
        ensureServiceAndLoad();
    }

    static void next() {
        if (queue.isEmpty()) return;
        index = (index + 1) % queue.size();
        ensureServiceAndLoad();
    }

    static void prev() {
        if (queue.isEmpty()) return;
        if (instance != null && instance.player != null && instance.player.getCurrentPosition() > 3000) {
            instance.player.seekTo(0);
            return;
        }
        index = (index - 1 + queue.size()) % queue.size();
        ensureServiceAndLoad();
    }

    static void toggle() {
        if (instance == null || instance.player == null) return;
        if (instance.player.isPlaying()) instance.player.pause();
        else instance.player.start();
        playing = instance.player.isPlaying();
        instance.updatePlaybackState();
        instance.updateNotification();
        if (onChange != null) onChange.run();
    }

    static int position() { return instance == null || instance.player == null ? 0 : instance.player.getCurrentPosition(); }
    static int duration() {
        if (instance == null || instance.player == null) return 0;
        int d = instance.player.getDuration();
        if (d <= 0 && index >= 0 && index < queue.size()) return (int) (queue.get(index).duration * 1000);
        return d;
    }

    private static void ensureServiceAndLoad() {
        if (index < 0 || index >= queue.size()) return;
        if (instance == null) {
            Intent i = new Intent(App.context(), PlayerService.class);
            App.context().startService(i);
            new Handler(Looper.getMainLooper()).postDelayed(() -> { if (instance != null) instance.load(true); }, 300);
        } else instance.load(true);
    }

    private void load(final boolean autoplay) {
        if (index < 0 || index >= queue.size()) return;
        final Api.Song song = queue.get(index);
        final int token = ++resolveToken;
        loading = song;
        playing = false;
        notice = "";
        if (onChange != null) onChange.run();
        startForegroundSoon();
        new Thread(() -> {
            final String url = Api.resolve(song);
            handler.post(() -> {
                if (token != resolveToken) return;
                if (url == null) {
                    playing = false;
                    notice = "《" + song.title + "》暂无原版完整音源，已暂停";
                    if (onChange != null) onChange.run();
                    updateNotification();
                    return;
                }
                try {
                    if (player != null) { player.reset(); } else {
                        player = new MediaPlayer();
                        player.setAudioStreamType(AudioManager.STREAM_MUSIC);
                        player.setWakeMode(PlayerService.this, PowerManager.PARTIAL_WAKE_LOCK);
                        player.setOnCompletionListener(mp -> next());
                        player.setOnPreparedListener(mp -> {
                            mp.start();
                            playing = true;
                            notice = "";
                            Store.addRecent(song);
                            updateMetadata();
                            updateNotification();
                            if (onChange != null) onChange.run();
                            handler.removeCallbacks(progressTick);
                            handler.post(progressTick);
                        });
                        player.setOnErrorListener((mp, what, extra) -> { playing = false; notice = "播放失败"; if (onChange != null) onChange.run(); next(); return true; });
                    }
                    if (!wakeLock.isHeld()) wakeLock.acquire(6 * 60 * 60 * 1000L);
                    player.setDataSource(url);
                    player.prepareAsync();
                } catch (Exception e) {
                    playing = false;
                    notice = "播放失败：" + e.getMessage();
                    if (onChange != null) onChange.run();
                    updateNotification();
                }
            });
        }).start();
    }

    private void startForegroundSoon() {
        try {
            startForeground(1, buildNotification());
        } catch (Exception ignore) {}
    }

    private void updatePlaybackState() {
        if (session == null) return;
        long pos = position();
        long speed = playing ? 1L : 0L;
        PlaybackState state = new PlaybackState.Builder()
                .setActions(PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE
                        | PlaybackState.ACTION_SKIP_TO_NEXT | PlaybackState.ACTION_SKIP_TO_PREVIOUS | PlaybackState.ACTION_SEEK_TO)
                .setState(playing ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, pos, speed)
                .build();
        session.setPlaybackState(state);
        if (onProgress != null) onProgress.run();
    }

    private void updateMetadata() {
        if (index < 0 || index >= queue.size() || session == null) return;
        Api.Song song = queue.get(index);
        android.media.MediaMetadata.Builder b = new android.media.MediaMetadata.Builder()
                .putString(android.media.MediaMetadata.METADATA_KEY_TITLE, song.title)
                .putString(android.media.MediaMetadata.METADATA_KEY_ARTIST, song.artist)
                .putString(android.media.MediaMetadata.METADATA_KEY_ALBUM, song.album)
                .putLong(android.media.MediaMetadata.METADATA_KEY_DURATION, duration());
        try {
            if (song.cover != null && !song.cover.isEmpty()) {
                java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL(song.cover).openConnection();
                c.setConnectTimeout(5000); c.setReadTimeout(5000);
                c.setRequestProperty("User-Agent", Api.UA);
                Bitmap bmp = BitmapFactory.decodeStream(c.getInputStream());
                if (bmp != null) b.putBitmap(android.media.MediaMetadata.METADATA_KEY_ALBUM_ART, bmp);
            }
        } catch (Exception ignore) {}
        session.setMetadata(b.build());
    }

    private PendingIntent pi(String action) {
        Intent i = new Intent(this, PlayerService.class).setAction(action);
        return PendingIntent.getService(this, action.hashCode(), i, PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0));
    }

    private Notification buildNotification() {
        Api.Song song = index >= 0 && index < queue.size() ? queue.get(index) : null;
        String title = song == null ? "豆豆音乐" : song.title;
        String artist = song == null ? "" : song.artist;
        Intent open = new Intent(this, MainActivity.class);
        PendingIntent content = PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0));
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) b = new Notification.Builder(this, "doudou_play");
        else b = new Notification.Builder(this);
        b.setContentTitle(title).setContentText(artist.isEmpty() ? "选择一首歌开始" : artist)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentIntent(content)
                .setOngoing(true)
                .setShowWhen(false)
                .addAction(android.R.drawable.ic_media_previous, "上一首", pi("prev"))
                .addAction(playing ? android.R.drawable.ic_media_pause : android.R.drawable.ic_media_play, playing ? "暂停" : "播放", pi("toggle"))
                .addAction(android.R.drawable.ic_media_next, "下一首", pi("next"));
        if (Build.VERSION.SDK_INT >= 21) b.setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken()).setShowActionsInCompactView(0, 1, 2));
        return b.build();
    }

    private void updateNotification() {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            nm.notify(1, buildNotification());
        } catch (Exception ignore) {}
    }

    @Override public void onDestroy() {
        playing = false;
        handler.removeCallbacksAndMessages(null);
        if (player != null) { try { player.release(); } catch (Exception ignore) {} player = null; }
        if (session != null) { session.release(); session = null; }
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        instance = null;
        super.onDestroy();
    }
}


