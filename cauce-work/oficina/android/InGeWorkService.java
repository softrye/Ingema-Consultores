package com.ingema.ingeplus;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.IBinder;

// Servicio en primer plano de la oficina de Cauce Work: mantiene viva la app (presencia y llamada)
// cuando el usuario sale de ella, con una notificación fija. Tipo «micrófono» (y «cámara» si se usa).
public final class InGeWorkService extends Service {
    private static final String CHANNEL = "cauce_work_oficina";
    private static final int ID = 7462;
    private static boolean withCamera = false;

    public static void start(Context context, boolean camera) {
        withCamera = camera;
        final Intent i = new Intent(context, InGeWorkService.class);
        try {
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(i); else context.startService(i);
        } catch (Throwable ignored) { }
    }

    public static void stop(Context context) {
        try { context.stopService(new Intent(context, InGeWorkService.class)); } catch (Throwable ignored) { }
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        final NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null)
            nm.createNotificationChannel(new NotificationChannel(CHANNEL, "Oficina de Cauce Work", NotificationManager.IMPORTANCE_LOW));
        final Intent open = getPackageManager().getLaunchIntentForPackage(getPackageName());
        final PendingIntent pi = PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        final Notification.Builder b = Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(this, CHANNEL) : new Notification.Builder(this);
        final Notification n = b.setContentTitle("Sigues en la oficina")
                .setContentText("Cauce Work · tus compañeros te ven conectado")
                .setSmallIcon(android.R.drawable.ic_btn_speak_now)
                .setOngoing(true).setContentIntent(pi).build();
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                int type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE;
                if (withCamera) type |= ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA;
                startForeground(ID, n, type);
            } else startForeground(ID, n);
        } catch (Throwable e) { stopSelf(); }
        return START_STICKY;
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
