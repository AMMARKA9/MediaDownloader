package com.me.tanzil

// منطق خالص بلا اعتماد على أندرويد (قابل للاختبار وحده)

fun findUrl(s: String): String =
    Regex("https?://[^\\s<>\"]+").find(s)?.value?.trimEnd('.', ',', '،', ')', ']') ?: ""

fun safeName(s: String): String =
    s.replace(Regex("[/\\\\:*?\"<>|%\\p{Cntrl}]"), "_").trim().trim('.').take(80)

fun jobId(url: String, type: String, name: String): String =
    java.security.MessageDigest.getInstance("SHA-1").digest("$url\n$type\n$name".toByteArray())
        .take(8).joinToString("") { "%02x".format(it.toInt() and 0xff) }

fun isNetworkError(message: String): Boolean {
    val m = message.lowercase()
    return listOf("timed out", "timeout", "connection", "network", "unable to download", "temporary failure",
        "name resolution", "errno 7").any { it in m } && "403" !in m && "404" !in m
}

fun friendlyError(message: String): String {
    val m = message.lowercase()
    return when {
        "private" in m || "login" in m || "sign in" in m || "cookies" in m -> "المحتوى خاص أو يتطلب تسجيل دخول."
        "unsupported url" in m -> "هذا الرابط غير مدعوم."
        "no space left" in m || "enospc" in m -> "لا توجد مساحة كافية في الجهاز."
        "403" in m -> "رفض الموقع الطلب. حدّث المحرك ثم أعد المحاولة."
        "404" in m || "not available" in m || "removed" in m -> "المقطع غير متاح أو حُذف."
        isNetworkError(message) -> "تعذر الاتصال. تحقق من الإنترنت ثم أعد المحاولة."
        else -> "تعذر إكمال العملية. حدّث المحرك ثم أعد المحاولة.\n" +
            message.lines().lastOrNull { it.isNotBlank() }.orEmpty().take(120)
    }
}

fun formatSize(bytes: Long): String = when {
    bytes <= 0 -> ""
    bytes >= 1L shl 30 -> "%.1f غ.ب".format(java.util.Locale.US, bytes / (1L shl 30).toDouble())
    else -> "%.0f م.ب".format(java.util.Locale.US, maxOf(1.0, bytes / (1L shl 20).toDouble()))
}

fun stageOf(line: String): String? = when {
    line.startsWith("[Merger]") -> "دمج الصوت والصورة"
    line.startsWith("[ExtractAudio]") -> "تحويل الصوت"
    line.startsWith("[download]") -> "تنزيل"
    else -> null
}

fun speedOf(line: String): String? = Regex("\\sat\\s+([\\d.]+\\s?[KMG]?i?B/s)").find(line)?.groupValues?.get(1)

fun formatEta(seconds: Long): String =
    if (seconds <= 0) "" else "%d:%02d".format(java.util.Locale.US, seconds / 60, seconds % 60)

// يعزل النص اللاتيني حتى لا يختلط ترتيبه داخل السطر العربي
fun ltr(s: String): String = "\u2066$s\u2069"
