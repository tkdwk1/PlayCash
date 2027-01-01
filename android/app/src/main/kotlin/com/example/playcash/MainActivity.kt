package com.example.playcash

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensureNotificationChannels()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "playcash/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ensureChannels" -> {
                        ensureNotificationChannels()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ensureNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return

        val channels = listOf(
            NotificationChannel(
                "playcash_rewards_pv",
                "보상·매치 알림 (팝업+진동)",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "매치 정산, 상자 지급, 상품권 발급 알림 (상단 팝업 + 진동)"
                enableVibration(true)
            },
            NotificationChannel(
                "playcash_rewards_p",
                "보상·매치 알림 (팝업·무진동)",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "매치 정산, 상자 지급, 상품권 발급 알림 (상단 팝업, 진동 없음)"
                enableVibration(false)
                vibrationPattern = longArrayOf(0L)
            },
            NotificationChannel(
                "playcash_rewards_v",
                "보상·매치 알림 (일반·진동)",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "매치 정산, 상자 지급, 상품권 발급 알림 (알림창 표시 + 진동)"
                enableVibration(true)
            },
            NotificationChannel(
                "playcash_rewards_silent",
                "보상·매치 알림 (팝업·진동 끄기)",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "매치 정산, 상자 지급, 상품권 발급 알림 (무음·무진동·조용한 알림)"
                enableVibration(false)
                vibrationPattern = longArrayOf(0L)
                setSound(null, null)
            },
        )
        manager.createNotificationChannels(channels)
    }
}
