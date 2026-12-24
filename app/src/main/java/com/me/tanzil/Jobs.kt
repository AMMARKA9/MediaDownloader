package com.me.tanzil

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.mutableStateListOf
import com.yausername.youtubedl_android.YoutubeDL
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import kotlin.concurrent.thread

enum class Status { QUEUED, RUNNING, PAUSED, FAILED, DONE }

data class Job(
    val id: String, val url: String, val type: String, val name: String, val title: String,
    val status: Status = Status.QUEUED, val progress: Float = 0f, val detail: String = "",
    val uri: String? = null, val mime: String? = null,
) {
    val isVideo get() = type.first().isDigit()
    val label get() = if (isVideo) "فيديو ${type}p" else "صوت ${type.uppercase()}"
}

/** قائمة التنزيلات. التعديل على [list] من الخيط الرئيسي فقط. */
object Jobs {
    val list = mutableStateListOf<Job>()
    // رمز التشغيل الحالي لكل عنصر؛ حذفه يعني «توقف»
    val tokens = ConcurrentHashMap<String, Long>()
    private val counter = AtomicLong()
    private val locks = ConcurrentHashMap<String, Any>()
    private var loaded = false

    fun lock(id: String): Any = locks.getOrPut(id) { Any() }
    fun dir(c: Context, id: String) = File(c.getExternalFilesDir(null) ?: c.filesDir, "jobs/$id")
    private fun prefs(c: Context) = c.getSharedPreferences("jobs", Context.MODE_PRIVATE)

    fun load(c: Context) {
        if (loaded) return
        loaded = true
        runCatching {
            val a = JSONArray(prefs(c).getString("list", "[]"))
            for (i in 0 until a.length()) {
                val o = a.getJSONObject(i)
                var status = Status.valueOf(o.getString("status"))
                // أُغلق التطبيق أثناء التنزيل: يظهر متوقفاً ويمكن استئنافه
                if (status == Status.RUNNING || status == Status.QUEUED) status = Status.PAUSED
                list.add(Job(o.getString("id"), o.getString("url"), o.getString("type"), o.getString("name"),
                    o.getString("title"), status, if (status == Status.DONE) 1f else 0f, o.optString("detail"),
                    o.optString("uri").ifEmpty { null }, o.optString("mime").ifEmpty { null }))
            }
        }
    }

    private fun save(c: Context) {
        val a = JSONArray()
        list.forEach {
            a.put(JSONObject().put("id", it.id).put("url", it.url).put("type", it.type).put("name", it.name)
                .put("title", it.title).put("status", it.status.name).put("detail", it.detail)
                .put("uri", it.uri ?: "").put("mime", it.mime ?: ""))
        }
        prefs(c).edit().putString("list", a.toString()).apply()
    }

    fun update(c: Context, id: String, persist: Boolean = false, change: (Job) -> Job) {
        val i = list.indexOfFirst { it.id == id }
        if (i < 0) return
        list[i] = change(list[i])
        if (persist) save(c)
    }

    /** يعيد false إذا كان الطلب نفسه جارياً بالفعل. */
    fun add(c: Context, url: String, type: String, name: String, title: String): Boolean {
        load(c)
        val id = jobId(url, type, name)
        if (tokens.containsKey(id)) return false
        list.removeAll { it.id == id }
        list.add(0, Job(id, url, type, name, title))
        start(c, id)
        return true
    }

    fun start(c: Context, id: String) {
        if (tokens.containsKey(id)) return
        val token = counter.incrementAndGet()
        tokens[id] = token
        update(c, id, true) { it.copy(status = Status.QUEUED, detail = "") }
        c.startForegroundService(Intent(c, DownloadService::class.java).putExtra("id", id).putExtra("token", token))
    }

    private fun kill(id: String) {
        val token = tokens.remove(id) ?: return
        thread { runCatching { YoutubeDL.getInstance().destroyProcessById("p$token") } }
    }

    fun pause(c: Context, id: String) {
        kill(id)
        update(c, id, true) { it.copy(status = Status.PAUSED, detail = "") }
    }

    fun pauseAll(c: Context) = tokens.keys.toList().forEach { pause(c, it) }

    fun remove(c: Context, id: String) {
        kill(id)
        list.removeAll { it.id == id }
        save(c)
        val app = c.applicationContext
        thread { synchronized(lock(id)) { if (!tokens.containsKey(id)) dir(app, id).deleteRecursively() } }
    }
}
