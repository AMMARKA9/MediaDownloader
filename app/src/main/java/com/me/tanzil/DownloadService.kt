package com.me.tanzil

import android.app.*
import android.content.*
import android.net.Uri
import android.os.*
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import java.io.File
import java.util.concurrent.Executors

fun view(uri: Uri, mime: String) = Intent(Intent.ACTION_VIEW)
    .setDataAndType(uri, mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

class DownloadService : Service() {
    private val pool = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())
    private val nm by lazy { getSystemService(NotificationManager::class.java) }
    // تُقرأ وتُعدَّل من الخيط الرئيسي فقط
    private var pending = 0
    private var lastStartId = 0

    override fun onBind(i: Intent?): IBinder? = null

    private fun note(text: String, percent: Int? = null, open: PendingIntent? = null, ongoing: Boolean = false) =
        Notification.Builder(this, "dl")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("تنزيل").setContentText(text).setOnlyAlertOnce(true).setOngoing(ongoing)
            .setContentIntent(open ?: PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
            .apply { if (percent != null) setProgress(100, percent, false) }.build()

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        nm.createNotificationChannel(NotificationChannel("dl", "التنزيلات", NotificationManager.IMPORTANCE_LOW))
        startForeground(1, note("جارٍ التنزيل", ongoing = true))
        Jobs.load(this)
        lastStartId = startId
        val id = intent?.getStringExtra("id")
        val token = intent?.getLongExtra("token", 0L) ?: 0L
        val job = Jobs.list.firstOrNull { it.id == id }
        if (job == null) {
            if (pending == 0) stopSelf(startId)
            return START_NOT_STICKY
        }
        pending++
        pool.execute {
            try {
                synchronized(Jobs.lock(job.id)) { run(job, token) }
            } finally {
                main.post {
                    if (--pending == 0) {
                        stopForeground(STOP_FOREGROUND_REMOVE)
                        stopSelf(lastStartId)
                    }
                }
            }
        }
        return START_NOT_STICKY
    }

    // أندرويد 15 يحدد مدة خدمات dataSync
    override fun onTimeout(startId: Int, fgsType: Int) {
        Jobs.pauseAll(this)
        stopSelf()
    }

    private fun alive(job: Job, token: Long) = Jobs.tokens[job.id] == token

    /** يحدّث العنصر على الخيط الرئيسي ما دام هذا التشغيل ساري المفعول. */
    private fun post(job: Job, token: Long, persist: Boolean = false, change: (Job) -> Job) {
        main.post { if (alive(job, token)) Jobs.update(applicationContext, job.id, persist, change) }
    }

    private fun finish(job: Job, token: Long, change: (Job) -> Job) {
        main.post {
            if (Jobs.tokens.remove(job.id, token)) Jobs.update(applicationContext, job.id, true, change)
        }
    }

    private fun run(job: Job, token: Long) {
        var attempt = 1
        while (alive(job, token)) {
            try {
                download(job, token)
                return
            } catch (e: Exception) {
                if (!alive(job, token)) return
                val message = e.message.orEmpty()
                if (attempt < 3 && isNetworkError(message)) {
                    post(job, token) { it.copy(detail = "إعادة المحاولة ($attempt من 2)…") }
                    Thread.sleep(3000L * attempt)
                    attempt++
                } else {
                    finish(job, token) { it.copy(status = Status.FAILED, detail = friendlyError(message)) }
                    nm.notify(job.id.hashCode(), note("لم يكتمل: ${job.title}"))
                    return
                }
            }
        }
    }

    private fun download(job: Job, token: Long) {
        post(job, token, true) { it.copy(status = Status.RUNNING, detail = "تحضير") }
        val dir = Jobs.dir(applicationContext, job.id).apply { mkdirs() }
        val req = YoutubeDLRequest(job.url)
        req.addOption("--no-playlist")
        req.addOption("--retries", 10)
        req.addOption("--concurrent-fragments", 4)
        req.addOption("-o", "${dir.absolutePath}/${job.name.ifEmpty { "%(title).80B" }}.%(ext)s")
        if (job.isVideo) {
            req.addOption("-S", "res:${job.type},ext:mp4:m4a")
            req.addOption("--merge-output-format", "mp4")
        } else {
            req.addOption("-f", "ba[ext=m4a]/ba/b")
            req.addOption("-x")
            req.addOption("--audio-format", job.type)
        }
        var shown = -1
        var stage = "تحضير"
        Engine.use(applicationContext) {
            if (!alive(job, token)) return@use
            YoutubeDL.getInstance().execute(req, "p$token") { p, eta, line ->
                if (!alive(job, token)) {
                    YoutubeDL.getInstance().destroyProcessById("p$token")
                } else {
                    val next = stageOf(line) ?: stage
                    val n = p.toInt().coerceIn(0, 100)
                    if (n != shown || next != stage) {
                        shown = n; stage = next
                        val detail = if (next == "تنزيل")
                            listOfNotNull(next, speedOf(line)?.let(::ltr),
                                formatEta(eta).ifEmpty { null }?.let { "متبقي ${ltr(it)}" }).joinToString("  ·  ")
                        else next
                        post(job, token) { it.copy(progress = n / 100f, detail = detail) }
                        nm.notify(1, note("${job.title}  $n%", n, ongoing = true))
                    }
                }
            }
        }
        if (!alive(job, token)) return
        post(job, token) { it.copy(detail = "حفظ الملف") }
        save(job, token, dir)
    }

    private fun save(job: Job, token: Long, dir: File) {
        val files = dir.listFiles()?.filter { it.isFile && it.extension !in listOf("part", "ytdl") }.orEmpty()
        val wanted = if (job.isVideo) "mp4" else job.type
        val file = files.filter { it.extension == wanted }.maxByOrNull { it.length() }
            ?: files.maxByOrNull { it.length() } ?: error("لم يُنشأ أي ملف")
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension)
            ?: if (job.isVideo) "video/*" else "audio/*"
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, file.name)
            put(MediaStore.Downloads.MIME_TYPE, mime)
            put(MediaStore.Downloads.RELATIVE_PATH, "Download/Tanzil")
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: error("تعذر إنشاء الملف")
        try {
            contentResolver.openOutputStream(uri)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
            contentResolver.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        dir.deleteRecursively()
        finish(job, token) {
            it.copy(status = Status.DONE, progress = 1f, detail = "", uri = uri.toString(), mime = mime)
        }
        val open = PendingIntent.getActivity(this, uri.hashCode(), view(uri, mime), PendingIntent.FLAG_IMMUTABLE)
        nm.notify(job.id.hashCode(), note("اكتمل: ${job.title}", open = open))
    }
}
