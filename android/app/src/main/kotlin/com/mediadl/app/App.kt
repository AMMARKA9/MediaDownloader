package com.mediadl.app

import android.app.Application
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import java.util.concurrent.CountDownLatch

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

    fun start(app: Application) {
        Thread {
            try {
                YoutubeDL.getInstance().init(app)
                FFmpeg.getInstance().init(app)
            } catch (e: Throwable) {
                error = e.message ?: e.toString()
            } finally {
                latch.countDown()
            }
        }.start()
    }

    fun await() {
        latch.await()
    }

    fun status(): String {
        if (latch.count > 0L) return "loading"
        return if (error == null) "ready" else "error:" + error
    }
}
