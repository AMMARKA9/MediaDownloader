package com.mediadl.app

import android.content.Context
import com.yausername.youtubedl_android.YoutubeDL
import java.lang.reflect.InvocationTargetException

/**
 * Updates the bundled yt-dlp. Uses reflection so we do not depend on the exact
 * Kotlin signature / default arguments of the library across versions.
 */
object Updater {
    private fun channelArg(t: Class<*>): Any? {
        for (n in listOf("STABLE", "_STABLE")) {
            try { return t.getField(n).get(null) } catch (_: Throwable) {}
        }
        for (c in t.declaredClasses) {
            if (c.simpleName == "STABLE") {
                try { return c.getField("INSTANCE").get(null) } catch (_: Throwable) {}
            }
        }
        try {
            val comp = t.getField("Companion").get(null)
            val g = comp.javaClass.methods.firstOrNull { it.name == "getSTABLE" || it.name == "get_STABLE" }
            if (g != null) return g.invoke(comp)
        } catch (_: Throwable) {}
        return null
    }

    private fun statusText(r: Any?): String {
        val s = r?.toString() ?: ""
        return when {
            s.contains("ALREADY", true) -> "المحرك محدّث بالفعل"
            s.contains("DONE", true) -> "تم تحديث المحرك"
            s.isEmpty() -> "تم فحص التحديثات"
            else -> s
        }
    }

    fun update(ctx: Context): String {
        val yd = YoutubeDL.getInstance()
        val methods = yd.javaClass.methods
            .filter { it.name == "updateYoutubeDL" }
            .sortedByDescending { it.parameterTypes.size }
        var last: Throwable? = null
        for (m in methods) {
            val types = m.parameterTypes
            val args = arrayOfNulls<Any>(types.size)
            var ok = true
            for (i in types.indices) {
                val t = types[i]
                if (Context::class.java.isAssignableFrom(t)) {
                    args[i] = ctx
                } else if (t.simpleName.contains("UpdateChannel")) {
                    args[i] = channelArg(t)
                } else {
                    ok = false
                }
            }
            if (!ok) continue
            try {
                return statusText(m.invoke(yd, *args))
            } catch (e: InvocationTargetException) {
                last = e.targetException
            } catch (e: Throwable) {
                last = e
            }
        }
        throw last ?: IllegalStateException("واجهة التحديث غير متاحة في هذا الإصدار")
    }

    fun version(ctx: Context): String? {
        return try {
            val yd = YoutubeDL.getInstance()
            val m = yd.javaClass.methods.firstOrNull { it.name == "version" && it.parameterTypes.size == 1 }
            m?.invoke(yd, ctx)?.toString()
        } catch (_: Throwable) {
            null
        }
    }
}
