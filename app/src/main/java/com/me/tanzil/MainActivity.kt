package com.me.tanzil

import android.content.*
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.text.format.DateUtils
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import com.yausername.youtubedl_android.mapper.VideoInfo
import java.net.URL
import kotlin.concurrent.thread

class MainActivity : ComponentActivity() {
    private var link by mutableStateOf("")
    private var info by mutableStateOf<VideoInfo?>(null)
    private var thumb by mutableStateOf<ImageBitmap?>(null)
    private var loading by mutableStateOf(false)
    private var sheet by mutableStateOf(false)
    private var message by mutableStateOf("")
    private var dark by mutableStateOf(true)

    private val prefs by lazy { getSharedPreferences("app", MODE_PRIVATE) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        dark = prefs.getBoolean("dark", true)
        Jobs.load(applicationContext)
        if (savedInstanceState == null) receive(intent) else link = savedInstanceState.getString("link", "")
        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1)
        Engine.autoUpdate(this)
        setContent { App() }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("link", link)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); receive(intent) }

    private fun receive(i: Intent) {
        if (i.action == Intent.ACTION_SEND) i.getStringExtra(Intent.EXTRA_TEXT)?.let { setLink(findUrl(it)) }
    }

    private fun setLink(value: String) {
        if (value == link) return
        link = value
        info = null; thumb = null; loading = false; sheet = false; message = ""
    }

    private fun clipboardUrl(): String {
        val clip = getSystemService(ClipboardManager::class.java).primaryClip
        return findUrl(clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString().orEmpty())
    }

    // أندرويد يسمح بقراءة الحافظة فقط حين يكون التطبيق في الواجهة
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || link.isNotEmpty()) return
        val url = clipboardUrl()
        if (url.isNotEmpty() && url != prefs.getString("seen", "")) {
            prefs.edit().putString("seen", url).apply()
            setLink(url)
        }
    }

    private fun analyze() {
        if (info != null) { sheet = true; return }
        val asked = link
        val url = findUrl(asked)
        loading = true; message = ""
        thread {
            runCatching {
                val i = Engine.use(applicationContext) {
                    YoutubeDL.getInstance().getInfo(YoutubeDLRequest(url).apply { addOption("--no-playlist") })
                }
                val img = runCatching {
                    URL(i.thumbnail).openStream().use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
                }.getOrNull()
                i to img
            }.onSuccess { (i, img) ->
                runOnUiThread { if (link == asked) { info = i; thumb = img; loading = false; sheet = true } }
            }.onFailure { e ->
                runOnUiThread { if (link == asked) { loading = false; message = friendlyError(e.message.orEmpty()) } }
            }
        }
    }

    private fun updateEngine() {
        message = "جارٍ تحديث المحرك…"
        thread {
            val result = runCatching { Engine.update(applicationContext) }
                .getOrElse { "فشل التحديث. تحقق من الإنترنت." }
            runOnUiThread { message = result }
        }
    }

    private fun toggleTheme() {
        dark = !dark
        prefs.edit().putBoolean("dark", dark).apply()
    }

    @Composable
    private fun App() {
        SideEffect {
            val clear = android.graphics.Color.TRANSPARENT
            val style = if (dark) SystemBarStyle.dark(clear) else SystemBarStyle.light(clear, clear)
            enableEdgeToEdge(style, style)
        }
        AppTheme(dark) {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    Home()
                }
                val i = info
                if (sheet && i != null) Options(i)
            }
        }
    }

    @Composable
    private fun Home() {
        LazyColumn(Modifier.safeDrawingPadding().padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(vertical = 16.dp)) {
            item {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("تنزيل", Modifier.weight(1f), style = MaterialTheme.typography.headlineMedium,
                        color = MaterialTheme.colorScheme.primary)
                    TextButton(::updateEngine) { Text("تحديث المحرك") }
                    TextButton(::toggleTheme) { Text(if (dark) "فاتح" else "داكن") }
                }
            }
            item {
                OutlinedTextField(link, ::setLink, Modifier.fillMaxWidth(), singleLine = true,
                    shape = RoundedCornerShape(16.dp), label = { Text("رابط الفيديو") },
                    textStyle = MaterialTheme.typography.bodyLarge.copy(textDirection = TextDirection.Ltr),
                    trailingIcon = { TextButton({ setLink(clipboardUrl()) }) { Text("لصق") } })
            }
            if (findUrl(link).isNotEmpty()) item {
                Button(::analyze, Modifier.fillMaxWidth().height(56.dp), enabled = !loading,
                    shape = RoundedCornerShape(16.dp)) {
                    Text(if (loading) "جارٍ قراءة الرابط…" else "تحميل")
                }
            }
            if (message.isNotEmpty()) item { Text(message, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            item {
                Text(if (Jobs.list.isEmpty()) "الصق رابطاً أو شاركه إلى التطبيق للبدء" else "التنزيلات",
                    Modifier.padding(top = 8.dp), style = MaterialTheme.typography.titleMedium)
            }
            items(Jobs.list, key = { it.id }) { JobCard(it) }
        }
    }

    @Composable
    private fun JobCard(job: Job) {
        val colors = MaterialTheme.colorScheme
        Card(Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp), border = BorderStroke(1.dp, colors.outline),
            colors = CardDefaults.cardColors(containerColor = colors.surface)) {
            Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(job.title, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.titleMedium)
                Row(Modifier.fillMaxWidth()) {
                    val state = when (job.status) {
                        Status.QUEUED -> "في الانتظار"
                        Status.RUNNING -> job.detail
                        Status.PAUSED -> "متوقف مؤقتاً"
                        Status.FAILED -> "لم يكتمل"
                        Status.DONE -> "اكتمل"
                    }
                    Text("${job.label}  ·  $state", Modifier.weight(1f), color = colors.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall)
                    if (job.status == Status.RUNNING) Text("${(job.progress * 100).toInt()}%",
                        fontFamily = FontFamily.Monospace, color = colors.primary)
                }
                if (job.status == Status.RUNNING || job.status == Status.QUEUED)
                    LinearProgressIndicator(progress = { job.progress }, modifier = Modifier.fillMaxWidth())
                if (job.status == Status.FAILED)
                    Text(job.detail, color = colors.error, style = MaterialTheme.typography.bodySmall)
                Row {
                    when (job.status) {
                        Status.QUEUED, Status.RUNNING ->
                            TextButton({ Jobs.pause(applicationContext, job.id) }) { Text("إيقاف مؤقت") }
                        Status.PAUSED -> TextButton({ Jobs.start(applicationContext, job.id) }) { Text("استئناف") }
                        Status.FAILED -> TextButton({ Jobs.start(applicationContext, job.id) }) { Text("إعادة المحاولة") }
                        Status.DONE -> {
                            TextButton({ open(job) }) { Text("فتح") }
                            TextButton({ share(job) }) { Text("مشاركة") }
                        }
                    }
                    Spacer(Modifier.weight(1f))
                    TextButton({ Jobs.remove(applicationContext, job.id) }) {
                        Text(if (job.status == Status.DONE) "إخفاء" else "إلغاء", color = colors.onSurfaceVariant)
                    }
                }
            }
        }
    }

    private fun open(job: Job) {
        runCatching { startActivity(view(Uri.parse(job.uri), job.mime ?: "*/*")) }
            .onFailure { message = "تعذر فتح الملف. ربما حُذف أو لا يوجد تطبيق يشغّله." }
    }

    private fun share(job: Job) {
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType(job.mime)
            .putExtra(Intent.EXTRA_STREAM, Uri.parse(job.uri))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
    }

    private fun sizeFor(i: VideoInfo, height: Int): String {
        val formats = i.formats.orEmpty()
        fun size(bytes: Long, approx: Long) = if (bytes > 0) bytes else approx
        val video = formats.filter { it.height == height && it.vcodec != "none" }
            .maxByOrNull { size(it.fileSize, it.fileSizeApproximate) } ?: return ""
        var total = size(video.fileSize, video.fileSizeApproximate)
        if (total <= 0) return ""
        if (video.acodec == "none") total += formats.filter { it.vcodec == "none" && it.acodec != "none" }
            .maxOfOrNull { size(it.fileSize, it.fileSizeApproximate) } ?: 0L
        return formatSize(total)
    }

    @OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
    @Composable
    private fun Options(i: VideoInfo) {
        var audio by remember(i) { mutableStateOf(false) }
        var type by remember(i) { mutableStateOf("") }
        var name by remember(i) { mutableStateOf("") }
        ModalBottomSheet({ sheet = false }) {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    thumb?.let {
                        Image(it, null, Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(16.dp)),
                            contentScale = ContentScale.Crop)
                    }
                    Text(i.title.orEmpty(), style = MaterialTheme.typography.titleMedium, maxLines = 2)
                    Text("${i.uploader.orEmpty()} · ${DateUtils.formatElapsedTime(i.duration.toLong())}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilterChip(!audio, { audio = false; type = "" }, { Text("فيديو") })
                        FilterChip(audio, { audio = true; type = "m4a" }, { Text("صوت") })
                    }
                    val heights = i.formats?.filter { it.vcodec != "none" }?.map { it.height }?.filter { it > 0 }
                        ?.distinct()?.sortedDescending()?.take(5).orEmpty().ifEmpty { listOf(720) }
                    val options = if (audio) listOf("m4a", "mp3", "aac") else heights.map { "$it" }
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        options.forEach { o ->
                            val text = if (audio) o.uppercase()
                            else listOf(ltr("${o}p"), sizeFor(i, o.toInt())).filter { it.isNotEmpty() }.joinToString("  ·  ")
                            FilterChip(type == o, { type = o }, { Text(text) })
                        }
                    }
                    OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), singleLine = true,
                        label = { Text("اسم الملف (اختياري)") })
                    Button({
                        val added = Jobs.add(applicationContext, findUrl(link), type, safeName(name),
                            safeName(name).ifEmpty { i.title ?: findUrl(link) })
                        sheet = false
                        message = if (added) "" else "هذا التنزيل موجود في القائمة"
                    }, Modifier.fillMaxWidth().height(56.dp), enabled = type.isNotEmpty(),
                        shape = RoundedCornerShape(16.dp)) { Text("بدء التحميل") }
                }
            }
        }
    }
}
