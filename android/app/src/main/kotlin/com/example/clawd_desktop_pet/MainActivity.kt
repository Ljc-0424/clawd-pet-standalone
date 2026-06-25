package com.example.clawd_desktop_pet

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.clawd_desktop_pet/floating"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler {
            call, result ->
            when (call.method) {
                "showOverlay" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")))
                        result.error("PERMISSION_DENIED", "需要悬浮窗权限", null)
                    } else {
                        startService(Intent(this, FloatingPetService::class.java))
                        result.success(true)
                    }
                }
                "hideOverlay" -> {
                    stopService(Intent(this, FloatingPetService::class.java))
                    result.success(true)
                }
                "resizeOverlay" -> {
                    val size = call.arguments as? Int ?: 120
                    FloatingPetService.resize(size)
                    result.success(true)
                }
                "updateAnimConfig" -> {
                    val json = call.arguments as? String ?: "{}"
                    getSharedPreferences("clawd_prefs", MODE_PRIVATE).edit()
                        .putString("anim_config", json).apply()
                    FloatingPetService.updateAnimConfig(json)
                    result.success(true)
                }
                "forceState" -> {
                    val state = call.arguments as? String ?: "idle"
                    FloatingPetService.forceState(state)
                    result.success(true)
                }
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                }
                "openOverlaySettings" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:$packageName")))
                    result.success(true)
                }
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName")))
                    result.success(true)
                }
                "checkPermissions" -> {
                    val overlayOk = Settings.canDrawOverlays(this)
                    val am = getSystemService(ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager
                    val enabledServices = am.getEnabledAccessibilityServiceList(
                        android.accessibilityservice.AccessibilityServiceInfo.FEEDBACK_GENERIC)
                    val accessibilityOk = enabledServices.any {
                        it.resolveInfo.serviceInfo.packageName == packageName
                    }
                    result.success(mapOf("overlay" to overlayOk, "accessibility" to accessibilityOk))
                }
                else -> result.notImplemented()
            }
        }
    }
}
