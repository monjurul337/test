package com.mjstudio.mj_studio

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Background generation (screen off / sleep): foreground service.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ais/keepawake")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start" -> {
                            askNotifications()
                            GenerationService.update(
                                applicationContext,
                                call.argument<String>("title") ?: "MJ STUDIO",
                                call.argument<String>("text") ?: "Working...",
                                call.argument<Int>("done") ?: 0,
                                call.argument<Int>("total") ?: 0
                            )
                            result.success(true)
                        }
                        "stop" -> {
                            GenerationService.stop(applicationContext)
                            result.success(true)
                        }
                        "batteryOk" -> {
                            val pm = getSystemService(PowerManager::class.java)
                            result.success(pm.isIgnoringBatteryOptimizations(packageName))
                        }
                        "askBattery" -> {
                            try {
                                @Suppress("BatteryLife")
                                val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName"))
                                startActivity(i)
                            } catch (_: Exception) {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            }
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Throwable) {
                    result.error("keepawake", e.toString(), null)
                }
            }

        // Bundled FFmpeg: shipped in the APK as jniLibs/arm64-v8a/libffmpeg.so
        // and extracted by Android to nativeLibraryDir (executable folder).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ais/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "nativeLibDir" -> result.success(applicationInfo.nativeLibraryDir)
                    else -> result.notImplemented()
                }
            }

        // v1.24.11 — Animation Studio: "Save to Gallery" + local
        // cover frame. Runs on worker threads; results come back on
        // the UI thread. Android only (Dart disables it elsewhere).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.mjstudio.mj_studio/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveVideo" -> {
                        val path = call.argument<String>("path") ?: ""
                        val name =
                            call.argument<String>("name") ?: "mj_animation.mp4"
                        Thread {
                            try {
                                val ok = saveVideoToGallery(path, name)
                                runOnUiThread { result.success(ok) }
                            } catch (e: Throwable) {
                                runOnUiThread {
                                    result.error("save_failed", e.toString(), null)
                                }
                            }
                        }.start()
                    }
                    "captureCoverFrame" -> {
                        val path = call.argument<String>("path") ?: ""
                        val timeMs = (call.argument<Int>("timeMs") ?: 2000).toLong()
                        Thread {
                            try {
                                val bytes = captureCoverFrame(path, timeMs)
                                runOnUiThread { result.success(bytes) }
                            } catch (e: Throwable) {
                                runOnUiThread {
                                    result.error("cover_failed", e.toString(), null)
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ais/gecko")
        GeckoBridge.channel = ch
        val saCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ais/stable_audio")
        GeckoBridge.saChannel = saCh
        StableAudioWebViewActivity.saChannel = saCh
        ch.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "signIn" -> GeckoBridge.signIn(this, call.argument<String>("url"), result)
                        "refresh" -> GeckoBridge.refresh(this, result)
                        "geminiFetch" -> GeckoBridge.geminiFetch(
                            this, call.arguments as String, result)
                        "cookies" -> GeckoBridge.readCookies(this) { result.success(it) }
                        "browserOpen" -> {
                            GeckoBridge.browserOpen(this, call.argument<String>("url"))
                            result.success(true)
                        }
                        "browserClose" -> {
                            GeckoBridge.browserClose()
                            result.success(true)
                        }
                        "browserBasket" -> {
                            GeckoBridge.browserBasket(call.arguments as String)
                            result.success(true)
                        }
                        "browserStatus" -> {
                            GeckoBridge.browserStatus(call.arguments as String)
                            result.success(true)
                        }
                        "browserToast" -> {
                            GeckoBridge.browserToast(call.arguments as String)
                            result.success(true)
                        }
                        "browserFetch" -> GeckoBridge.browserFetch(this, call.arguments as String) {
                            result.success(it)
                        }
                        "browserCapture" -> GeckoBridge.browserCapture(call.arguments as String) {
                            result.success(it)
                        }
                        "browserIsOpen" -> result.success(GeckoBridge.hasBrowserSession())
                        // v1.24.17 — Animation Studio video driver
                        // (headless Gecko Task driver): hands a video
                        // job to the in-page Gemini driver. Returns
                        // true when posted at once, false when queued.
                        "browserVideoHeadless" -> result.success(
                            GeckoBridge.browserVideoHeadless(
                                this, call.arguments as String))
                        "browserVideoCancel" -> {
                            GeckoBridge.browserVideoCancel(
                                call.arguments as String)
                            result.success(true)
                        }
                        // v1.24.33 — reloads the hidden Gemini tab
                        // once so a stale pre-sign-in login page is
                        // replaced before a video retry.
                        "reloadGeminiTab" -> GeckoBridge.reloadGeminiTab(this) {
                            result.success(it)
                        }
                        "stableAudioSignIn" -> StableAudioWebViewActivity.startSignIn(this, result)
                        "stableAudioAutoCreate" -> StableAudioWebViewActivity.startAutoCreate(
                            this,
                            call.argument<String>("email") ?: "",
                            call.argument<String>("password") ?: "",
                            result
                        )
                        else -> result.notImplemented()
                    }
                } catch (e: Throwable) {
                    result.error("gecko", e.toString(), null)
                }
            }
    }

    private var askedNotifications = false

    /** v1.24.11 — copies [path] into Movies/MJ STUDIO (visible in the
     *  Gallery). Android 10+ via MediaStore (no permission needed);
     *  older phones write the public folder directly and trigger a
     *  media scan. Returns true on success. */
    private fun saveVideoToGallery(path: String, displayName: String): Boolean {
        val src = File(path)
        if (!src.exists() || src.length() == 0L) return false
        val name = if (displayName.endsWith(".mp4", true)) displayName
        else "$displayName.mp4"
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_MOVIES + "/MJ STUDIO")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values
            ) ?: return false
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(src).use { it.copyTo(out) }
                } ?: return false
                val done = ContentValues().apply {
                    put(MediaStore.Video.Media.IS_PENDING, 0)
                }
                resolver.update(uri, done, null, null)
                return true
            } catch (e: Throwable) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Throwable) {
                }
                throw e
            }
        }
        val dir = File(
            Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_MOVIES),
            "MJ STUDIO")
        if (!dir.exists() && !dir.mkdirs()) return false
        val dst = File(dir, name)
        FileInputStream(src).use { input ->
            FileOutputStream(dst).use { output -> input.copyTo(output) }
        }
        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(dst.absolutePath),
            arrayOf("video/mp4"),
            null)
        return true
    }

    /** v1.24.11 — one JPEG frame of [path] at [timeMs], via
     *  MediaMetadataRetriever (the framework decoder). Returns null
     *  when the file cannot be decoded. */
    private fun captureCoverFrame(path: String, timeMs: Long): ByteArray? {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val bitmap = retriever.getFrameAtTime(
                timeMs * 1000,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
            return out.toByteArray()
        } catch (_: Throwable) {
            return null
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }

    /** Android 13+: the progress notification needs permission (the
     * service works without it, but then it is invisible). Asked once. */
    private fun askNotifications() {
        if (askedNotifications || Build.VERSION.SDK_INT < 33) return
        askedNotifications = true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 77)
        }
    }
}
