package com.ingema.ingeplus;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.media.projection.MediaProjectionManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.livekit.android.ConnectOptions;
import io.livekit.android.LiveKit;
import io.livekit.android.LiveKitOverrides;
import io.livekit.android.RoomOptions;
import io.livekit.android.renderer.SurfaceViewRenderer;
import io.livekit.android.room.Room;
import io.livekit.android.room.participant.LocalParticipant;
import io.livekit.android.room.participant.RemoteParticipant;
import io.livekit.android.room.track.Track;
import io.livekit.android.room.track.TrackPublication;
import io.livekit.android.room.track.VideoTrack;
import io.livekit.android.room.track.screencapture.ScreenCaptureParams;
import kotlin.coroutines.EmptyCoroutineContext;
import kotlinx.coroutines.BuildersKt;

// Llamadas de la oficina de Cauce Work (LiveKit). Una sala a la vez: cercanía («prox») o sala de
// reunión. Todo lo que bloquea corre en un hilo propio; los cambios de vista van al hilo principal.
// Estado → C++ (FinanceService) por onCall(kind, json): 0 estado · 1 participantes · 2 error.
// Nunca se registran tokens ni contenido en el log.
public final class InGeWorkCall {
    public static final int SCREEN_REQUEST = 7461;
    private static final ExecutorService WORK = Executors.newSingleThreadExecutor();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static Room room;
    private static String roomName = "";
    private static boolean mic = true, cam = false, screen = false;
    private static FrameLayout panel;
    private static LinearLayout strip;
    private static final List<SurfaceViewRenderer> renderers = new ArrayList<>();
    private static boolean panelVisible = false;
    private static int panelTop = 0;
    private static Runnable poller;

    private InGeWorkCall() { }

    static native void onCall(int kind, String json);

    private static void emit(int kind, String json) { try { onCall(kind, json); } catch (Throwable ignored) { } }
    private static void state(String s) {
        try { emit(0, new JSONObject().put("state", s).put("room", roomName).put("mic", mic).put("cam", cam).put("screen", screen).toString()); }
        catch (Exception ignored) { }
    }

    // --------------------------------------------------------------- conectar / salir
    public static void connect(final Context context, final String url, final String token, final String name, final boolean withMic) {
        WORK.execute(() -> {
            try {
                leaveInternal();
                roomName = name;
                mic = withMic; cam = false; screen = false;
                state("CONNECTING");
                final Room r = LiveKit.INSTANCE.create(context.getApplicationContext(), new RoomOptions(), new LiveKitOverrides());
                BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> r.connect(url, token, new ConnectOptions(), cont));
                room = r;
                final LocalParticipant me = r.getLocalParticipant();
                BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> me.setMicrophoneEnabled(withMic, cont));
                InGeWorkService.start(context, false);
                state("CONNECTED");
                MAIN.post(InGeWorkCall::startPolling);
            } catch (Throwable e) {
                emit(2, "{\"error\":\"connect\"}");
                state("OFF");
            }
        });
    }

    public static void leave(final Context context) {
        WORK.execute(() -> { leaveInternal(); state("OFF"); });
    }

    private static void leaveInternal() {
        MAIN.post(InGeWorkCall::stopPolling);
        if (room != null) {
            try { room.disconnect(); } catch (Throwable ignored) { }
            try { room.release(); } catch (Throwable ignored) { }
            room = null;
        }
        roomName = ""; cam = false; screen = false;
        MAIN.post(InGeWorkCall::clearRenderers);
    }

    // --------------------------------------------------------------- micrófono / cámara / pantalla
    public static void setMic(final boolean on) {
        WORK.execute(() -> {
            final Room r = room; if (r == null) { mic = on; state("OFF"); return; }
            try { BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> r.getLocalParticipant().setMicrophoneEnabled(on, cont)); mic = on; }
            catch (Throwable e) { emit(2, "{\"error\":\"mic\"}"); }
            state("CONNECTED");
        });
    }

    public static void setCamera(final Context context, final boolean on) {
        WORK.execute(() -> {
            final Room r = room; if (r == null) { emit(2, "{\"error\":\"nocall\"}"); return; }
            try {
                BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> r.getLocalParticipant().setCameraEnabled(on, cont));
                cam = on;
                if (on) InGeWorkService.start(context, true);
            } catch (Throwable e) { emit(2, "{\"error\":\"camera\"}"); }
            state("CONNECTED");
        });
    }

    // Compartir pantalla: Android pide permiso con su propia pantalla (también en tablets).
    public static void requestScreenShare(final Activity activity) {
        MAIN.post(() -> {
            if (room == null) { emit(2, "{\"error\":\"nocall\"}"); return; }
            final MediaProjectionManager mpm = (MediaProjectionManager) activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE);
            activity.startActivityForResult(mpm.createScreenCaptureIntent(), SCREEN_REQUEST);
        });
    }

    public static boolean onActivityResult(int requestCode, int resultCode, final Intent data) {
        if (requestCode != SCREEN_REQUEST) return false;
        if (resultCode != Activity.RESULT_OK || data == null) { emit(2, "{\"error\":\"screen_denied\"}"); return true; }
        WORK.execute(() -> {
            final Room r = room; if (r == null) return;
            try {
                final ScreenCaptureParams params = new ScreenCaptureParams(data, null, null, null);
                BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> r.getLocalParticipant().setScreenShareEnabled(true, params, cont));
                screen = true;
            } catch (Throwable e) { emit(2, "{\"error\":\"screen\"}"); }
            state("CONNECTED");
        });
        return true;
    }

    public static void stopScreenShare() {
        WORK.execute(() -> {
            final Room r = room; if (r == null) return;
            try { BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE, (scope, cont) -> r.getLocalParticipant().setScreenShareEnabled(false, null, cont)); }
            catch (Throwable ignored) { }
            screen = false;
            state("CONNECTED");
        });
    }

    // --------------------------------------------------------------- participantes (cada 1 s)
    private static void startPolling() {
        stopPolling();
        poller = new Runnable() { @Override public void run() {
            final Room r = room;
            if (r == null) return;
            try {
                final JSONArray list = new JSONArray();
                for (RemoteParticipant p : r.getRemoteParticipants().values()) {
                    final JSONObject o = new JSONObject();
                    o.put("name", p.getName() == null ? "" : p.getName());
                    o.put("speaking", p.isSpeaking());
                    o.put("mic", p.isMicrophoneEnabled());
                    o.put("cam", p.isCameraEnabled());
                    o.put("screen", p.isScreenShareEnabled());
                    list.put(o);
                }
                emit(1, list.toString());
                if (panelVisible) refreshRenderers(r);
            } catch (Throwable ignored) { }
            MAIN.postDelayed(this, 1000);
        } };
        MAIN.post(poller);
    }

    private static void stopPolling() { if (poller != null) MAIN.removeCallbacks(poller); poller = null; }

    // --------------------------------------------------------------- videos (franja nativa sobre la oficina)
    public static void setVideoPanel(final Activity activity, final boolean visible, final int topPx) {
        MAIN.post(() -> {
            panelVisible = visible; panelTop = topPx;
            if (panel == null && visible) {
                panel = new FrameLayout(activity);
                strip = new LinearLayout(activity);
                strip.setOrientation(LinearLayout.HORIZONTAL);
                strip.setGravity(Gravity.CENTER_HORIZONTAL);
                panel.addView(strip, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
                activity.addContentView(panel, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
            }
            if (panel != null) {
                panel.setVisibility(visible ? android.view.View.VISIBLE : android.view.View.GONE);
                panel.setPadding(0, topPx, 0, 0);
                panel.setClickable(false);
                if (!visible) clearRenderers();
                else if (room != null) refreshRenderers(room);
            }
        });
    }

    private static void clearRenderers() {
        for (SurfaceViewRenderer v : renderers) { try { v.release(); } catch (Throwable ignored) { } }
        renderers.clear();
        if (strip != null) strip.removeAllViews();
    }

    private static List<VideoTrack> videoTracks(Room r) {
        final List<VideoTrack> out = new ArrayList<>();
        final TrackPublication mine = r.getLocalParticipant().getTrackPublication(Track.Source.CAMERA);
        if (mine != null && mine.getTrack() instanceof VideoTrack) out.add((VideoTrack) mine.getTrack());
        for (RemoteParticipant p : r.getRemoteParticipants().values()) {
            for (Track.Source src : new Track.Source[] { Track.Source.SCREEN_SHARE, Track.Source.CAMERA }) {
                final TrackPublication pub = p.getTrackPublication(src);
                if (pub != null && pub.getTrack() instanceof VideoTrack) out.add((VideoTrack) pub.getTrack());
            }
        }
        return out;
    }

    private static void refreshRenderers(Room r) {
        if (strip == null) return;
        final List<VideoTrack> tracks = videoTracks(r);
        if (tracks.size() == renderers.size()) return;
        clearRenderers();
        final int size = (int) (strip.getResources().getDisplayMetrics().density * 110);
        for (VideoTrack t : tracks) {
            final SurfaceViewRenderer v = new SurfaceViewRenderer(strip.getContext());
            r.initVideoRenderer(v);
            v.setBackgroundColor(Color.BLACK);
            final LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(size, (int) (size * 1.33));
            lp.setMargins(8, 0, 8, 0);
            strip.addView(v, lp);
            t.addRenderer(v);
            renderers.add(v);
        }
    }

    public static boolean isActive() { return room != null; }
    public static boolean hasCamera() { return cam || Build.VERSION.SDK_INT < 0; }
}
