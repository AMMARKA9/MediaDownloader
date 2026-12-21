bool isUrl(String s) => s.startsWith('http://') || s.startsWith('https://');

String extractUrl(String raw) {
  final m = RegExp(r'https?://\S+').firstMatch(raw);
  return m != null ? m.group(0)! : raw.trim();
}

bool hasListParam(String url) =>
    Uri.tryParse(url)?.queryParameters.containsKey('list') ?? false;

bool singleVideoHint(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return false;
  return u.host.contains('youtu.be') || u.queryParameters.containsKey('v');
}

/// A YouTube "watch?v=..&list=.." link means one video inside a list: default to the single video.
bool defaultPlaylistMode(String url) => !singleVideoHint(url);

String qualityLabel(String code) {
  switch (code) {
    case 'best':
      return 'أفضل جودة';
    case 'mp3_320':
      return 'MP3 · 320kbps';
    case 'mp3_192':
      return 'MP3 · 192kbps';
    case 'mp3_128':
      return 'MP3 · 128kbps';
    case 'm4a':
      return 'M4A · أفضل جودة';
    default:
      return int.tryParse(code) != null ? '${code}p' : code;
  }
}

const List<String> kAudioQualities = ['mp3_320', 'mp3_192', 'mp3_128', 'm4a'];
const List<String> kVideoQualities = ['best', '1080', '720', '480', '360'];

String fmtDuration(int s) {
  if (s <= 0) return '';
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
}

String fmtBytes(int b) {
  if (b <= 0) return '0 B';
  const u = ['B', 'KB', 'MB', 'GB'];
  double v = b.toDouble();
  int i = 0;
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${u[i]}';
}
