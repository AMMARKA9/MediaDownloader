package com.mediadl.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingSharedUrl: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val ch = MethodChannel(messenger, "com.mediadl.app/engine")
        ch.setMethodCallHandler { call, result -> handle(call, result) }
        channel = ch

        EventChannel(messenger, "com.mediadl.app/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                EventHub.sink = events
            }

            override fun onCancel(arguments: Any?) {
                EventHub.sink = null
            }
        })

        extractSharedUrl(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val url = extractSharedUrl(intent)
        if (url != null) {
            pendingSharedUrl = null
            channel?.invokeMethod("sharedUrl", url)
        }
    }

    private fun extractSharedUrl(i: Intent?): String? {
        if (i == null || i.action != Intent.ACTION_SEND) return null
        val text = i.getStringExtra(Intent.EXTRA_TEXT) ?: return null
        val m = Regex("""https?://\S+""").find(text) ?: return null
        val url = m.value.trimEnd(')', ']', '.', ',', '"', '\'')
        pendingSharedUrl = url
        i.action = null
        return url
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "analyze" -> {
                val url = call.argument<String>("url") ?: ""
                val noPlaylist = call.argument<Boolean>("noPlaylist") ?: false
                DownloadCenter.analyze(url, noPlaylist) { map, err ->
                    runOnUiThread {
                        if (map != null) result.success(map) else result.error("ANALYZE", err, null)
                    }
                }
            }
            "download" -> {
                val id = DownloadCenter.enqueue(
                    call.argument<String>("url") ?: "",
                    call.argument<Boolean>("isAudio") ?: false,
                    call.argument<String>("quality") ?: "best",
                    call.argument<Boolean>("noPlaylist") ?: false,
                    call.argument<String>("title") ?: "",
                    call.argument<String>("infoId") ?: ""
                )
                result.success(id)
            }
            "cancel" -> {
                DownloadCenter.cancel(call.argument<String>("id") ?: "")
                result.success(null)
            }
            "getActive" -> result.success(DownloadCenter.active())
            "getHistory" -> result.success(DownloadCenter.history())
            "deleteHistory" -> {
                DownloadCenter.deleteHistory(
                    call.argument<String>("id") ?: "",
                    call.argument<Boolean>("deleteFile") ?: false
                )
                result.success(null)
            }
            "clearHistory" -> {
                DownloadCenter.clearHistory(call.argument<Boolean>("deleteFiles") ?: false)
                result.success(null)
            }
            "openFile" -> result.success(
                openFile(call.argument<String>("uri") ?: "", call.argument<String>("mime") ?: "*/*")
            )
            "getSharedUrl" -> {
                val u = pendingSharedUrl
                pendingSharedUrl = null
                result.success(u)
            }
            "engineStatus" -> result.success(Engine.status())
            "engineVersion" -> result.success(DownloadCenter.engineVersion())
            "updateEngine" -> DownloadCenter.updateEngine { map, err ->
                runOnUiThread {
                    if (map != null) result.success(map) else result.error("UPDATE", err, null)
                }
            }
            "getSettings" -> result.success(Settings.all(this))
            "setSetting" -> {
                Settings.set(this, call.argument<String>("key") ?: "", call.argument<Any>("value"))
                result.success(null)
            }
            "cacheSize" -> result.success(DownloadCenter.cacheSize())
            "clearCache" -> result.success(DownloadCenter.clearCache())
            "requestNotifPermission" -> {
                if (Build.VERSION.SDK_INT >= 33 &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun openFile(uri: String, mime: String): Boolean {
        return try {
            val i = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(Uri.parse(uri), mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(i)
            true
        } catch (e: Exception) {
            false
        }
    }
}
