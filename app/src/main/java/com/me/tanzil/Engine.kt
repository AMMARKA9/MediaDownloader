package com.me.tanzil

import android.content.Context
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import java.util.concurrent.locks.ReentrantReadWriteLock
import kotlin.concurrent.read
import kotlin.concurrent.thread

/** تهيئة محرك التنزيل وتحديثه؛ لا يُحدَّث أثناء استخدامه. */
object Engine {
    private val lock = ReentrantReadWriteLock()
    private const val DAY = 24 * 60 * 60 * 1000L

    @Synchronized
    private fun init(c: Context) {
        YoutubeDL.getInstance().init(c.applicationContext)
        FFmpeg.getInstance().init(c.applicationContext)
    }

    fun <T> use(c: Context, block: () -> T): T {
        init(c)
        return lock.read(block)
    }

    fun update(c: Context): String {
        init(c)
        if (!lock.writeLock().tryLock()) return "المحرك مشغول الآن، حاول بعد انتهاء التنزيل"
        try {
            val status = YoutubeDL.getInstance().updateYoutubeDL(c.applicationContext, YoutubeDL.UpdateChannel.STABLE)
            c.getSharedPreferences("app", Context.MODE_PRIVATE).edit()
                .putLong("updated", System.currentTimeMillis()).apply()
            return if (status == YoutubeDL.UpdateStatus.DONE) "تم تحديث المحرك" else "المحرك محدّث"
        } finally {
            lock.writeLock().unlock()
        }
    }

    fun autoUpdate(c: Context) {
        val app = c.applicationContext
        val last = app.getSharedPreferences("app", Context.MODE_PRIVATE).getLong("updated", 0)
        if (System.currentTimeMillis() - last < DAY) return
        thread { runCatching { update(app) } }
    }
}
