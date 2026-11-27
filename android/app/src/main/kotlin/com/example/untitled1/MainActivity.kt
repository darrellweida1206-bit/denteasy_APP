package com.example.untitled1

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            val channel = android.app.NotificationChannel("visits", "Reservasi DentEasy",
                android.app.NotificationManager.IMPORTANCE_HIGH)
            getSystemService(android.app.NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
