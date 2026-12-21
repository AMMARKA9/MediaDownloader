package com.mediadl.app

import android.app.Application
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        DownloadCenter.attach(this)
        Engine.start(this)
    }
}

/** Initialises yt-dlp + FFmpeg once, in the background (first launch extracts Python, can take a while). */
object Engine {
    private val latch = CountDownLatch(1)

    @Volatile
    var error: String? = null

    @Volatile
    var updating = false

    fun start(app: Application) {
        Thread {
            try {
                YoutubeDL.getInstance().init(app)
                FFmpeg.getInstance().init(app)
                if (Settings.autoUpdate(app) && Settings.updateDue(app)) {
                    updating = true
                    Settings.markUpdateTry(app)
                    val ex = Executors.newSingleThreadExecutor()
                    try {
                        ex.submit(Callable { Updater.update(app) }).get(30, TimeUnit.SECONDS)
                    } catch (_: Throwable) {
                    } finally {
                        ex.shutdownNow()
                    }
                }
            } catch (e: Throwable) {
                error = e.message ?: e.toString()
            } finally {
                updating = false
                latch.countDown()
            }
        }.start()
    }

    fun await() {
        latch.await()
    }

    fun status(): String {
        if (latch.count > 0L) return if (updating) "updating" else "loading"
        return if (error == null) "ready" else "error:" + error
    }
}
