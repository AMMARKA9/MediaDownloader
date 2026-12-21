package com.mediadl.app

import android.content.Context

/** App settings, stored natively so Kotlin (service) and Flutter (UI) share one source of truth. */
object Settings {
    private fun p(ctx: Context) = ctx.getSharedPreferences("settings", Context.MODE_PRIVATE)

    fun all(ctx: Context): Map<String, Any?> {
        val s = p(ctx)
        return mapOf(
            "theme" to (s.getString("theme", "system") ?: "system"),
            "defaultAudio" to s.getBoolean("defaultAudio", false),
            "defaultQuality" to (s.getString("defaultQuality", "best") ?: "best"),
            "defaultAudioQuality" to (s.getString("defaultAudioQuality", "mp3_320") ?: "mp3_320"),
            "ask" to s.getBoolean("ask", true),
            "maxConcurrent" to s.getInt("maxConcurrent", 2),
            "autoUpdate" to s.getBoolean("autoUpdate", true)
        )
    }

    fun set(ctx: Context, key: String, value: Any?) {
        val e = p(ctx).edit()
        when (key) {
            "theme", "defaultQuality", "defaultAudioQuality" -> e.putString(key, value?.toString() ?: "")
            "defaultAudio", "ask", "autoUpdate" -> e.putBoolean(key, value == true)
            "maxConcurrent" -> {
                val n = ((value as? Number)?.toInt() ?: 2).coerceIn(1, 3)
                e.putInt(key, n)
                DownloadCenter.setLimit(n)
            }
        }
        e.apply()
    }

    fun maxConcurrent(ctx: Context): Int = p(ctx).getInt("maxConcurrent", 2).coerceIn(1, 3)

    fun autoUpdate(ctx: Context): Boolean = p(ctx).getBoolean("autoUpdate", true)

    fun updateDue(ctx: Context): Boolean {
        val last = p(ctx).getLong("lastUpdateTry", 0L)
        return System.currentTimeMillis() - last > 24L * 60 * 60 * 1000
    }

    fun markUpdateTry(ctx: Context) {
        p(ctx).edit().putLong("lastUpdateTry", System.currentTimeMillis()).apply()
    }
}
