package com.masterpalm.cipa.cipa_denuncias

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                "cipa_admin",
                "Alertas administrativos",
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            ch.description = "Nova denúncia e mensagens do apoio psicológico"
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(ch)
        }
        super.onCreate(savedInstanceState)
    }
}
