package com.mediadl.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.EventChannel
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock

/** Pushes events to Flutter (always on the main thread). */
object EventHub {
    @Volatile
    var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    fun emit(map: Map<String, Any?>) {
        main.post { sink?.success(map) }
    }
}

object DownloadCenter {
    const val FG_ID = 1001
    const val CH_PROGRESS = "progress"
    const val CH_DONE = "done"
    const val ACTION_CANCEL_ALL = "com.mediadl.app.CANCEL_ALL"
    private const val REL_ROOT = "Download/MediaDownloader"
    private const val INFO_MAX_AGE_MS = 90L * 60 * 1000

    private lateinit var app: Context
    private val pool = Executors.newCachedThreadPool()
    private val jobs = ConcurrentHashMap<String, DlJob>()

    // Concurrency gate: at most `limit` downloads run at once (user setting).
    private val lock = ReentrantLock()
    private val cond = lock.newCondition()
    private var running = 0

    @Volatile
    private var limit = 2

    private val itemRegex = Regex("""Downloading item (\d+) of (\d+)""")
    private val skipExt = setOf(
        "part", "ytdl", "temp", "tmp", "json", "jpg", "jpeg", "png", "webp",
        "vtt", "srt", "description", "lrc"
    )
    private val fmtPart = Regex("""\.f(\d+|hls|dash|http)[\w-]*\.\w+$""")
    private val streamRegex = Regex("""Downloading \d+ format\(s\): (\S+)""")
    private val svcLock = Any()
    private val audioExt = setOf("mp3", "m4a", "opus", "ogg", "aac", "wav", "flac", "weba")
    private val stageOrder = listOf("engine", "extract", "download", "merge", "save")
    private val stageNames = mapOf(
        "engine" to "تهيئة",
        "extract" to "استخراج",
        "download" to "تنزيل",
        "merge" to "دمج",
        "save" to "حفظ"
    )

    class DlJob(
        val id: String,
        val url: String,
        val isAudio: Boolean,
        val quality: String,
        val noPlaylist: Boolean,
        val infoId: String,
        var title: String
    ) {
        @Volatile var state = "queued"
        @Volatile var stage = "queued"
        @Volatile var progress = 0.0
        @Volatile var message = "في قائمة الانتظار"
        @Volatile var cancelled = false
        @Volatile var index = 1
        @Volatile var total = 1
        @Volatile var itemBest = 0.0
        @Volatile var streams = 1
        @Volatile var dest = 0
        @Volatile var lastEmit = 0L
        @Volatile var startedAt = 0L
        @Volatile var endedAt = 0L
        @Volatile var stageStart = 0L
        val timings = ConcurrentHashMap<String, Long>()

        fun timingsText(): String {
            val parts = ArrayList<String>()
            for (s in stageOrder) {
                val ms = timings[s] ?: continue
                val sec = ms / 1000
                parts.add((stageNames[s] ?: s) + " " + (if (sec < 1) "أقل من 1" else sec.toString()) + "ث")
            }
            return parts.joinToString(" • ")
        }

        fun toMap(): Map<String, Any?> = mapOf(
            "id" to id,
            "title" to title,
            "state" to state,
            "stage" to stage,
            "progress" to progress,
            "message" to message,
            "isAudio" to isAudio,
            "index" to index,
            "total" to total,
            "startedAt" to startedAt,
            "endedAt" to endedAt,
            "timings" to timingsText()
        )
    }

    fun attach(ctx: Context) {
        app = ctx.applicationContext
        limit = Settings.maxConcurrent(app)
        val nm = app.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CH_PROGRESS, "التنزيلات الجارية", NotificationManager.IMPORTANCE_LOW)
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_DONE, "اكتمال التنزيل", NotificationManager.IMPORTANCE_DEFAULT)
        )
        try {
            val now = System.currentTimeMillis()
            infoDir().listFiles()?.forEach { if (now - it.lastModified() > 2L * 60 * 60 * 1000) it.delete() }
        } catch (_: Throwable) {
        }
    }

    fun setLimit(n: Int) {
        lock.lock()
        try {
            limit = n
            cond.signalAll()
        } finally {
            lock.unlock()
        }
    }

    private fun acquire(job: DlJob): Boolean {
        lock.lock()
        try {
            while (running >= limit) {
                if (job.cancelled) return false
                cond.await(500, TimeUnit.MILLISECONDS)
            }
            if (job.cancelled) return false
            running++
            return true
        } finally {
            lock.unlock()
        }
    }

    private fun release() {
        lock.lock()
        try {
            running--
            cond.signalAll()
        } finally {
            lock.unlock()
        }
    }

    private fun infoDir(): File {
        val d = File(app.cacheDir, "info")
        d.mkdirs()
        return d
    }

    // ---------------------------------------------------------------- analyze

    private fun str(o: JSONObject, key: String): String =
        if (o.isNull(key)) "" else o.optString(key, "")

    private fun pickThumb(o: JSONObject): String {
        val t = str(o, "thumbnail")
        if (t.isNotEmpty()) return t
        val arr = o.optJSONArray("thumbnails") ?: return ""
        for (i in arr.length() - 1 downTo 0) {
            val u = arr.optJSONObject(i)?.let { str(it, "url") } ?: ""
            if (u.isNotEmpty()) return u
        }
        return ""
    }

    /**
     * One yt-dlp run extracts everything we need. For a single video the raw JSON is cached on disk
     * and later passed to the download via --load-info-json, so the slow extraction happens only once.
     */
    fun analyze(url: String, noPlaylist: Boolean, cb: (Map<String, Any?>?, String?) -> Unit) {
        pool.execute {
            try {
                Engine.await()
                Engine.error?.let { throw IllegalStateException("تعذر تشغيل المحرك: $it") }
                val req = YoutubeDLRequest(url)
                req.addOption("--dump-single-json")
                req.addOption("--no-warnings")
                req.addOption("--flat-playlist")
                req.addOption(if (noPlaylist) "--no-playlist" else "--yes-playlist")
                req.addOption("--socket-timeout", "20")
                val resp = YoutubeDL.getInstance().execute(req, "analyze-" + UUID.randomUUID()) { _, _, _ -> }
                val raw = resp.out.trim()
                val j = JSONObject(raw)

                val isPlaylist = str(j, "_type") == "playlist"
                val entries = j.optJSONArray("entries")
                var thumb = pickThumb(j)
                if (thumb.isEmpty() && entries != null && entries.length() > 0) {
                    entries.optJSONObject(0)?.let { thumb = pickThumb(it) }
                }
                val heights = java.util.TreeSet<Int>()
                val formats = j.optJSONArray("formats")
                if (formats != null) {
                    for (i in 0 until formats.length()) {
                        val f = formats.optJSONObject(i) ?: continue
                        val h = if (f.isNull("height")) 0 else f.optInt("height", 0)
                        val vc = str(f, "vcodec")
                        if (h > 0 && vc != "none") heights.add(h)
                    }
                }
                var infoId = ""
                if (!isPlaylist) {
                    try {
                        val id = UUID.randomUUID().toString()
                        File(infoDir(), "$id.json").writeText(raw)
                        infoId = id
                    } catch (_: Throwable) {
                    }
                }
                val uploader = str(j, "uploader").ifEmpty { str(j, "channel") }
                val map = HashMap<String, Any?>()
                map["title"] = str(j, "title").ifEmpty { url }
                map["thumbnail"] = thumb
                map["uploader"] = uploader
                map["duration"] = if (j.isNull("duration")) 0 else j.optDouble("duration", 0.0).toInt()
                map["isPlaylist"] = isPlaylist
                map["count"] = entries?.length() ?: 0
                map["heights"] = heights.descendingSet().toList()
                map["infoId"] = infoId
                cb(map, null)
            } catch (e: Throwable) {
                cb(null, friendly(e))
            }
        }
    }

    // --------------------------------------------------------------- download

    fun enqueue(
        url: String,
        isAudio: Boolean,
        quality: String,
        noPlaylist: Boolean,
        title: String,
        infoId: String
    ): String {
        val job = DlJob(UUID.randomUUID().toString(), url, isAudio, quality, noPlaylist, infoId, title.ifEmpty { url })
        synchronized(svcLock) {
            jobs[job.id] = job
            try {
                ContextCompat.startForegroundService(app, Intent(app, DownloadService::class.java))
            } catch (_: Throwable) {
            }
        }
        push(job, true)
        pool.execute { run(job) }
        return job.id
    }

    private fun buildRequest(job: DlJob, tmp: File, infoFile: File?): YoutubeDLRequest {
        val r = YoutubeDLRequest(job.url)
        if (infoFile != null) r.addOption("--load-info-json", infoFile.absolutePath)
        r.addOption("-o", File(tmp, "%(playlist_index&{} - |)s%(title).100B.%(ext)s").absolutePath)
        r.addOption("--newline")
        r.addOption("--no-warnings")
        r.addOption("--no-mtime")
        r.addOption("--embed-metadata")
        r.addOption("-N", "8")
        r.addOption("--retries", "5")
        r.addOption("--fragment-retries", "5")
        r.addOption("--socket-timeout", "30")
        r.addOption(if (job.noPlaylist) "--no-playlist" else "--yes-playlist")

        if (job.isAudio) {
            r.addOption("-f", "ba/b")
            r.addOption("-x")
            when (job.quality) {
                "m4a" -> r.addOption("--audio-format", "m4a")
                "mp3_192" -> { r.addOption("--audio-format", "mp3"); r.addOption("--audio-quality", "192K") }
                "mp3_128" -> { r.addOption("--audio-format", "mp3"); r.addOption("--audio-quality", "128K") }
                else -> { r.addOption("--audio-format", "mp3"); r.addOption("--audio-quality", "320K") }
            }
        } else {
            r.addOption("-f", "bv*+ba/b")
            val h = job.quality.toIntOrNull()
            val res = if (h != null) "res:$h" else "res"
            r.addOption("-S", "$res,vcodec:h264,acodec:m4a")
            r.addOption("--merge-output-format", "mp4")
        }
        return r
    }

    private fun attempt(job: DlJob, tmp: File, infoFile: File?): Throwable? {
        return try {
            YoutubeDL.getInstance().execute(buildRequest(job, tmp, infoFile), job.id) { p, eta, line ->
                onProgress(job, p.toDouble(), eta.toLong(), line)
            }
            null
        } catch (e: Throwable) {
            e
        }
    }

    private fun isOutput(f: File): Boolean {
        if (!f.isFile || f.length() <= 0L) return false
        val ext = f.extension.lowercase()
        return ext !in skipExt && !ext.startsWith("part") && !fmtPart.containsMatchIn(f.name)
    }

    private fun hasOutput(tmp: File): Boolean = tmp.walkTopDown().any { isOutput(it) }

    private fun setStage(job: DlJob, st: String) {
        if (job.stage == st) return
        val now = SystemClock.elapsedRealtime()
        closeStage(job, now)
        job.stage = st
        job.stageStart = now
    }

    private fun closeStage(job: DlJob, now: Long = SystemClock.elapsedRealtime()) {
        if (job.stageStart > 0L && job.stage in stageOrder) {
            job.timings[job.stage] = (job.timings[job.stage] ?: 0L) + (now - job.stageStart)
        }
        job.stageStart = 0L
    }

    private fun run(job: DlJob) {
        val tmp = File(app.cacheDir, "dl/" + job.id)
        var gated = false
        try {
            if (!acquire(job)) {
                finishJob(job, "cancelled", "تم الإلغاء")
                return
            }
            gated = true
            job.startedAt = System.currentTimeMillis()
            job.state = "running"
            setStage(job, "engine")
            job.message = "جاري تهيئة المحرك…"
            push(job, true)
            Engine.await()
            val engineError = Engine.error
            if (engineError != null) {
                finishJob(job, "error", "تعذر تشغيل المحرك: $engineError")
                return
            }
            tmp.mkdirs()
            setStage(job, "extract")
            job.message = "جاري استخراج الروابط…"
            push(job, true)

            val cached = if (job.infoId.isNotEmpty()) File(infoDir(), job.infoId + ".json") else null
            val infoFile = cached?.takeIf {
                it.exists() && System.currentTimeMillis() - it.lastModified() < INFO_MAX_AGE_MS
            }
            if (job.cancelled) {
                finishJob(job, "cancelled", "تم الإلغاء")
                return
            }
            var failure = attempt(job, tmp, infoFile)
            if (!job.cancelled && failure != null && infoFile != null && !hasOutput(tmp)) {
                // Cached info may have expired: retry with a fresh extraction.
                tmp.deleteRecursively()
                tmp.mkdirs()
                job.itemBest = 0.0
                job.progress = 0.0
                setStage(job, "extract")
                job.message = "إعادة المحاولة باستخراج جديد…"
                push(job, true)
                failure = attempt(job, tmp, null)
            }
            if (job.cancelled) {
                finishJob(job, "cancelled", "تم الإلغاء")
                return
            }
            setStage(job, "save")
            job.message = "جاري الحفظ في مجلد التنزيلات…"
            job.progress = 0.99
            push(job, true)
            val saved = saveFiles(job, tmp)
            when {
                saved > 0 && failure == null ->
                    finishJob(job, "done", "تم حفظ $saved ملف في Download/MediaDownloader")
                saved > 0 ->
                    finishJob(job, "done", "تم حفظ $saved ملف (تعذر تنزيل بعض العناصر)")
                else -> finishJob(job, "error", friendly(failure ?: IllegalStateException("لم يُنتج أي ملف")))
            }
        } catch (e: Throwable) {
            finishJob(job, "error", friendly(e))
        } finally {
            if (gated) release()
            try { tmp.deleteRecursively() } catch (_: Throwable) {}
            synchronized(svcLock) {
                jobs.remove(job.id)
                if (activeCount() == 0) {
                    try { app.stopService(Intent(app, DownloadService::class.java)) } catch (_: Throwable) {}
                    try { app.getSystemService(NotificationManager::class.java).cancel(FG_ID) } catch (_: Throwable) {}
                }
            }
        }
    }

    private fun onProgress(job: DlJob, p: Double, eta: Long, line: String) {
        itemRegex.find(line)?.let {
            job.index = it.groupValues[1].toInt()
            job.total = it.groupValues[2].toInt()
            job.itemBest = 0.0
            job.dest = 0
            job.streams = 1
        }
        streamRegex.find(line)?.let { job.streams = if (it.groupValues[1].contains('+')) 2 else 1 }
        if (line.contains("[download] Destination:")) job.dest++
        if (line.contains("[Merger]") || line.contains("[ExtractAudio]") ||
            line.contains("[VideoConvertor]") || line.contains("[Metadata]")
        ) {
            setStage(job, "merge")
            job.message = "جاري المعالجة والدمج…"
            push(job, true)
            return
        }
        if (p >= 0 || line.contains("[download] Destination")) {
            if (job.stage == "extract" || job.stage == "engine") {
                setStage(job, "download")
                push(job, true)
            }
        }
        if (p >= 0) {
            val frac = ((maxOf(job.dest, 1) - 1) + p / 100.0) / maxOf(job.streams, 1)
            job.itemBest = maxOf(job.itemBest, minOf(1.0, frac))
            val total = maxOf(job.total, 1)
            job.progress = minOf(0.98, ((job.index - 1) + job.itemBest) / total)
            val pct = (job.itemBest * 100).toInt()
            val prefix = if (total > 1) "عنصر ${job.index} من $total • " else ""
            val tail = if (eta > 0) " • المتبقي ${fmtEta(eta)}" else ""
            job.message = "$prefix$pct%$tail"
            push(job)
        }
    }

    private fun fmtEta(s: Long): String {
        val m = s / 60
        val sec = s % 60
        return if (m >= 60) "${m / 60}:${(m % 60).toString().padStart(2, '0')}:${sec.toString().padStart(2, '0')}"
        else "$m:${sec.toString().padStart(2, '0')}"
    }

    fun cancel(id: String) {
        val job = jobs[id] ?: return
        job.cancelled = true
        lock.lock()
        try { cond.signalAll() } finally { lock.unlock() }
        try { YoutubeDL.getInstance().destroyProcessById(id) } catch (_: Throwable) {}
    }

    fun cancelAll() {
        for (id in jobs.keys.toList()) cancel(id)
    }

    fun active(): List<Map<String, Any?>> =
        jobs.values.filter { it.state == "queued" || it.state == "running" }.map { it.toMap() }

    fun activeCount(): Int = jobs.values.count { it.state == "queued" || it.state == "running" }

    // ----------------------------------------------------- engine / cache tools

    fun updateEngine(cb: (Map<String, Any?>?, String?) -> Unit) {
        pool.execute {
            try {
                if (activeCount() > 0) throw IllegalStateException("أوقف التنزيلات الجارية أولاً ثم حدّث المحرك")
                Engine.await()
                Engine.updating = true
                val status = try { Updater.update(app) } finally { Engine.updating = false }
                cb(mapOf("status" to status, "version" to (Updater.version(app) ?: "")), null)
            } catch (e: Throwable) {
                cb(null, friendly(e))
            }
        }
    }

    fun engineVersion(): String = try { Updater.version(app) ?: "" } catch (_: Throwable) { "" }

    private fun dirSize(d: File): Long =
        if (!d.exists()) 0L else d.walkTopDown().filter { it.isFile }.sumOf { it.length() }

    fun cacheSize(): Long = dirSize(File(app.cacheDir, "dl")) + dirSize(infoDir())

    fun clearCache(): Long {
        val before = cacheSize()
        try { infoDir().deleteRecursively() } catch (_: Throwable) {}
        if (activeCount() == 0) {
            try { File(app.cacheDir, "dl").deleteRecursively() } catch (_: Throwable) {}
        }
        return maxOf(0L, before - cacheSize())
    }

    // ----------------------------------------------------------------- saving

    private fun mimeFor(ext: String): String = when (ext) {
        "mp4" -> "video/mp4"
        "mkv" -> "video/x-matroska"
        "webm" -> "video/webm"
        "mp3" -> "audio/mpeg"
        "m4a" -> "audio/mp4"
        "opus", "ogg" -> "audio/ogg"
        "aac" -> "audio/aac"
        "wav" -> "audio/x-wav"
        "flac" -> "audio/flac"
        else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
    }

    private fun sanitize(s: String): String {
        val t = s.replace(Regex("""[\\/:*?"<>|]"""), "_").trim().take(60)
        return if (t.isEmpty()) "قائمة تشغيل" else t
    }

    private fun saveFiles(job: DlJob, tmp: File): Int {
        val files = tmp.walkTopDown()
            .filter { isOutput(it) }
            .sortedBy { it.name }
            .toList()
        val folder = if (files.size > 1) REL_ROOT + "/" + sanitize(job.title) else REL_ROOT
        var n = 0
        for (f in files) {
            try {
                saveOne(job, f, folder)
                n++
            } catch (_: Throwable) {
            }
        }
        return n
    }

    private fun saveOne(job: DlJob, f: File, folder: String) {
        val resolver = app.contentResolver
        val ext = f.extension.lowercase()
        val mime = mimeFor(ext)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, f.name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri: Uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("تعذر إنشاء الملف في مجلد التنزيلات")
        try {
            val out = resolver.openOutputStream(uri) ?: throw IllegalStateException("تعذر فتح الملف للكتابة")
            out.use { o -> f.inputStream().use { it.copyTo(o) } }
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
        } catch (e: Throwable) {
            try { resolver.delete(uri, null, null) } catch (_: Throwable) {}
            throw e
        }
        val item = JSONObject()
        item.put("id", UUID.randomUUID().toString())
        item.put("title", f.nameWithoutExtension)
        item.put("uri", uri.toString())
        item.put("mime", mime)
        item.put("isAudio", job.isAudio || ext in audioExt)
        item.put("size", f.length())
        item.put("time", System.currentTimeMillis())
        HistoryStore.add(app, item)
    }

    fun history(): List<Map<String, Any?>> = HistoryStore.all(app).map { HistoryStore.toMap(it) }

    fun deleteHistory(id: String, deleteFile: Boolean) {
        val removed = HistoryStore.remove(app, id) ?: return
        if (deleteFile) {
            try { app.contentResolver.delete(Uri.parse(removed.optString("uri")), null, null) } catch (_: Throwable) {}
        }
    }

    fun clearHistory(deleteFiles: Boolean) {
        if (deleteFiles) {
            for (o in HistoryStore.all(app)) {
                try { app.contentResolver.delete(Uri.parse(o.optString("uri")), null, null) } catch (_: Throwable) {}
            }
        }
        HistoryStore.clear(app)
    }

    // ---------------------------------------------------- events/notifications

    private fun push(job: DlJob, force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - job.lastEmit < 250) return
        job.lastEmit = now
        EventHub.emit(job.toMap())
        if (activeCount() > 0) {
            try {
                app.getSystemService(NotificationManager::class.java).notify(FG_ID, buildNotification())
            } catch (_: Throwable) {
            }
        }
    }

    private fun finishJob(job: DlJob, state: String, message: String) {
        closeStage(job)
        job.endedAt = System.currentTimeMillis()
        job.state = state
        job.message = message
        if (state == "done") job.progress = 1.0
        push(job, true)
        if (state == "done" || state == "error") {
            try {
                val n = NotificationCompat.Builder(app, CH_DONE)
                    .setSmallIcon(R.drawable.ic_stat_download)
                    .setContentTitle(if (state == "done") "اكتمل التنزيل" else "فشل التنزيل")
                    .setContentText(if (state == "done") job.title else message)
                    .setAutoCancel(true)
                    .setContentIntent(openAppIntent())
                    .build()
                app.getSystemService(NotificationManager::class.java).notify(job.id.hashCode(), n)
            } catch (_: Throwable) {
            }
        }
    }

    private fun openAppIntent(): PendingIntent {
        val i = Intent(app, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(app, 0, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun cancelIntent(): PendingIntent {
        val i = Intent(app, DownloadService::class.java).setAction(ACTION_CANCEL_ALL)
        return PendingIntent.getService(app, 1, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun buildNotification(): android.app.Notification {
        val active = jobs.values.filter { it.state == "queued" || it.state == "running" }
        val b = NotificationCompat.Builder(app, CH_PROGRESS)
            .setSmallIcon(R.drawable.ic_stat_download)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openAppIntent())
            .addAction(0, "إلغاء", cancelIntent())
        when {
            active.isEmpty() ->
                b.setContentTitle("محمّل الوسائط").setContentText("جاري التحضير…").setProgress(0, 0, true)
            active.size == 1 -> {
                val j = active[0]
                b.setContentTitle(j.title).setContentText(j.message)
                    .setProgress(100, (j.progress * 100).toInt(), j.progress <= 0.0)
            }
            else -> {
                val avg = active.map { it.progress }.average()
                b.setContentTitle("${active.size} تنزيلات جارية")
                    .setContentText("متوسط التقدم ${(avg * 100).toInt()}%")
                    .setProgress(100, (avg * 100).toInt(), false)
            }
        }
        return b.build()
    }

    // ----------------------------------------------------------------- errors

    fun friendly(e: Throwable?): String {
        val raw = e?.message ?: e?.toString() ?: "خطأ غير معروف"
        val errLine = raw.lines().lastOrNull { it.contains("ERROR:") }?.substringAfter("ERROR:")?.trim()
        val msg = errLine ?: raw.trim()
        return when {
            msg.contains("Unsupported URL", true) -> "الرابط غير مدعوم أو لا يحتوي فيديو"
            msg.contains("Private video", true) -> "الفيديو خاص ولا يمكن تنزيله"
            msg.contains("Sign in", true) || msg.contains("login", true) ->
                "هذا المحتوى يتطلب تسجيل الدخول ولا يمكن تنزيله"
            msg.contains("Unable to resolve host", true) || msg.contains("timed out", true) ||
                msg.contains("Network is unreachable", true) -> "تحقق من اتصال الإنترنت"
            msg.length > 300 -> msg.take(300) + "…"
            else -> msg
        }
    }
}
