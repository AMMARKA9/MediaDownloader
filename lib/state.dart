import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native.dart';
import 'url_utils.dart';

class AppSettings {
  bool defaultAudio;
  String defaultQuality;
  String defaultAudioQuality;
  bool ask;
  int maxConcurrent;
  bool autoUpdate;

  AppSettings({
    this.defaultAudio = false,
    this.defaultQuality = 'best',
    this.defaultAudioQuality = 'mp3_320',
    this.ask = true,
    this.maxConcurrent = 2,
    this.autoUpdate = true,
  });

  factory AppSettings.fromMap(Map<String, dynamic> m) => AppSettings(
        defaultAudio: (m['defaultAudio'] ?? false) as bool,
        defaultQuality: (m['defaultQuality'] ?? 'best') as String,
        defaultAudioQuality: (m['defaultAudioQuality'] ?? 'mp3_320') as String,
        ask: (m['ask'] ?? true) as bool,
        maxConcurrent: (m['maxConcurrent'] as num?)?.toInt() ?? 2,
        autoUpdate: (m['autoUpdate'] ?? true) as bool,
      );

  String get quality => defaultAudio ? defaultAudioQuality : defaultQuality;
}

ThemeMode _modeFromString(String s) {
  switch (s) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

String _modeToString(ThemeMode m) {
  switch (m) {
    case ThemeMode.light:
      return 'light';
    case ThemeMode.dark:
      return 'dark';
    case ThemeMode.system:
      return 'system';
  }
}

/// Single source of truth shared by all pages.
class AppState extends ChangeNotifier {
  AppSettings s = AppSettings();
  final ValueNotifier<ThemeMode> themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
  final ValueNotifier<String?> incomingUrl = ValueNotifier<String?>(null);

  final Map<String, JobState> jobs = <String, JobState>{};
  String engine = 'loading';
  String engineVersion = '';
  bool updatingEngine = false;
  int historyTick = 0;

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _poll;
  int _readyTries = 0;

  String? _akey;
  Future<MediaInfo>? _afuture;
  DateTime _atime = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> init() async {
    try {
      final m = await Native.getSettings();
      s = AppSettings.fromMap(m);
      themeMode.value = _modeFromString((m['theme'] ?? 'system') as String);
    } catch (_) {}

    Native.onSharedUrl = (u) => incomingUrl.value = u;
    _sub = Native.events().listen(_onEvent);
    unawaited(Native.requestNotifPermission());

    try {
      final u = await Native.getSharedUrl();
      if (u != null && u.isNotEmpty) incomingUrl.value = u;
    } catch (_) {}

    try {
      final list = await Native.getActive();
      for (final j in list) {
        jobs[j.id] = j;
      }
    } catch (_) {}

    await _pollEngine();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _pollEngine());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _poll?.cancel();
    themeMode.dispose();
    incomingUrl.dispose();
    super.dispose();
  }

  Future<void> _pollEngine() async {
    try {
      final st = await Native.engineStatus();
      var changed = st != engine;
      engine = st;
      if (st == 'ready' && engineVersion.isEmpty) {
        _readyTries++;
        final v = await Native.engineVersion();
        if (v.isNotEmpty) {
          engineVersion = v;
          changed = true;
        }
      }
      if (changed) notifyListeners();
      // Stop polling once settled (ready with a known version, or failed).
      if ((st == 'ready' && (engineVersion.isNotEmpty || _readyTries >= 5)) || st.startsWith('error')) {
        _poll?.cancel();
        _poll = null;
      }
    } catch (_) {}
  }

  void _onEvent(Map<String, dynamic> e) {
    final j = JobState.fromMap(e);
    jobs[j.id] = j;
    if (j.state == 'done') historyTick++;
    notifyListeners();
  }

  // ---------------------------------------------------------------- jobs

  List<JobState> get jobList => jobs.values.toList().reversed.toList();

  int get activeCount => jobs.values.where((j) => !j.finished).length;

  void dismiss(String id) {
    jobs.remove(id);
    notifyListeners();
  }

  void clearFinished() {
    jobs.removeWhere((_, j) => j.finished);
    notifyListeners();
  }

  // ------------------------------------------------------------ analysis

  /// Analysis results are cached so the options sheet reuses the one started on paste/share.
  Future<MediaInfo> analyze(String url, bool noPlaylist) {
    final key = '$url|$noPlaylist';
    final fresh = DateTime.now().difference(_atime) < const Duration(minutes: 20);
    if (_akey == key && _afuture != null && fresh) return _afuture!;
    _akey = key;
    _atime = DateTime.now();
    final f = Native.analyze(url, noPlaylist: noPlaylist);
    _afuture = f;
    f.then((_) {}, onError: (Object _) {
      if (_akey == key) {
        _akey = null;
        _afuture = null;
      }
    });
    return f;
  }

  void prefetch(String url) {
    if (!isUrl(url)) return;
    final noPl = hasListParam(url) && !defaultPlaylistMode(url);
    analyze(url, noPl).then((_) {}, onError: (Object _) {});
  }

  Future<String> startDownload({
    required String url,
    required bool isAudio,
    required String quality,
    required bool noPlaylist,
    required String title,
    required String infoId,
  }) async {
    final id = await Native.download(
      url: url,
      isAudio: isAudio,
      quality: quality,
      noPlaylist: noPlaylist,
      title: title,
      infoId: infoId,
    );
    jobs.putIfAbsent(
      id,
      () => JobState(
        id: id,
        title: title,
        state: 'queued',
        stage: 'queued',
        progress: 0,
        message: 'في قائمة الانتظار',
        isAudio: isAudio,
        startedAt: 0,
        endedAt: 0,
        timings: '',
      ),
    );
    notifyListeners();
    return id;
  }

  // ------------------------------------------------------------ settings

  Future<void> setTheme(ThemeMode m) async {
    themeMode.value = m;
    await Native.setSetting('theme', _modeToString(m));
  }

  Future<void> setSetting(String key, Object value) async {
    switch (key) {
      case 'defaultAudio':
        s.defaultAudio = value as bool;
        break;
      case 'defaultQuality':
        s.defaultQuality = value as String;
        break;
      case 'defaultAudioQuality':
        s.defaultAudioQuality = value as String;
        break;
      case 'ask':
        s.ask = value as bool;
        break;
      case 'maxConcurrent':
        s.maxConcurrent = value as int;
        break;
      case 'autoUpdate':
        s.autoUpdate = value as bool;
        break;
    }
    notifyListeners();
    try {
      await Native.setSetting(key, value);
    } catch (_) {}
  }

  /// Returns a user-facing message.
  Future<String> updateEngine() async {
    if (updatingEngine) return 'التحديث جارٍ بالفعل';
    updatingEngine = true;
    notifyListeners();
    try {
      final r = await Native.updateEngine();
      final v = (r['version'] ?? '') as String;
      if (v.isNotEmpty) engineVersion = v;
      return ((r['status'] ?? 'تم') as String) + (v.isNotEmpty ? ' ($v)' : '');
    } on PlatformException catch (e) {
      return e.message ?? 'تعذر تحديث المحرك';
    } catch (_) {
      return 'تعذر تحديث المحرك';
    } finally {
      updatingEngine = false;
      notifyListeners();
    }
  }
}
