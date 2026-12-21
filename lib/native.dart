import 'dart:async';
import 'package:flutter/services.dart';

class MediaInfo {
  final String title;
  final String thumbnail;
  final String uploader;
  final int duration;
  final bool isPlaylist;
  final int count;
  final List<int> heights;
  final String infoId;

  MediaInfo({
    required this.title,
    required this.thumbnail,
    required this.uploader,
    required this.duration,
    required this.isPlaylist,
    required this.count,
    required this.heights,
    required this.infoId,
  });

  factory MediaInfo.fromMap(Map<String, dynamic> m) => MediaInfo(
        title: (m['title'] ?? '') as String,
        thumbnail: (m['thumbnail'] ?? '') as String,
        uploader: (m['uploader'] ?? '') as String,
        duration: (m['duration'] as num?)?.toInt() ?? 0,
        isPlaylist: (m['isPlaylist'] ?? false) as bool,
        count: (m['count'] as num?)?.toInt() ?? 0,
        heights: ((m['heights'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        infoId: (m['infoId'] ?? '') as String,
      );
}

class JobState {
  final String id;
  final String title;
  final String state; // queued | running | done | error | cancelled
  final String stage; // queued | engine | extract | download | merge | save
  final double progress;
  final String message;
  final bool isAudio;
  final int startedAt;
  final int endedAt;
  final String timings;

  JobState({
    required this.id,
    required this.title,
    required this.state,
    required this.stage,
    required this.progress,
    required this.message,
    required this.isAudio,
    required this.startedAt,
    required this.endedAt,
    required this.timings,
  });

  bool get finished => state == 'done' || state == 'error' || state == 'cancelled';

  factory JobState.fromMap(Map<String, dynamic> m) => JobState(
        id: m['id'] as String,
        title: (m['title'] ?? '') as String,
        state: (m['state'] ?? 'queued') as String,
        stage: (m['stage'] ?? 'queued') as String,
        progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
        message: (m['message'] ?? '') as String,
        isAudio: (m['isAudio'] ?? false) as bool,
        startedAt: (m['startedAt'] as num?)?.toInt() ?? 0,
        endedAt: (m['endedAt'] as num?)?.toInt() ?? 0,
        timings: (m['timings'] ?? '') as String,
      );
}

class HistoryItem {
  final String id;
  final String title;
  final String uri;
  final String mime;
  final bool isAudio;
  final int size;
  final int time;

  HistoryItem({
    required this.id,
    required this.title,
    required this.uri,
    required this.mime,
    required this.isAudio,
    required this.size,
    required this.time,
  });

  factory HistoryItem.fromMap(Map<String, dynamic> m) => HistoryItem(
        id: m['id'] as String,
        title: (m['title'] ?? '') as String,
        uri: (m['uri'] ?? '') as String,
        mime: (m['mime'] ?? '*/*') as String,
        isAudio: (m['isAudio'] ?? false) as bool,
        size: (m['size'] as num?)?.toInt() ?? 0,
        time: (m['time'] as num?)?.toInt() ?? 0,
      );
}

/// Bridge to the Kotlin layer (yt-dlp + FFmpeg).
class Native {
  static const MethodChannel _m = MethodChannel('com.mediadl.app/engine');
  static const EventChannel _e = EventChannel('com.mediadl.app/events');

  static void Function(String url)? onSharedUrl;

  static void init() {
    _m.setMethodCallHandler((call) async {
      if (call.method == 'sharedUrl') {
        onSharedUrl?.call(call.arguments as String);
      }
      return null;
    });
  }

  static Stream<Map<String, dynamic>> events() => _e
      .receiveBroadcastStream()
      .map((e) => Map<String, dynamic>.from(e as Map));

  static Future<MediaInfo> analyze(String url, {required bool noPlaylist}) async {
    final r = await _m
        .invokeMethod<Map>('analyze', {'url': url, 'noPlaylist': noPlaylist})
        .timeout(const Duration(seconds: 120));
    return MediaInfo.fromMap(Map<String, dynamic>.from(r!));
  }

  static Future<String> download({
    required String url,
    required bool isAudio,
    required String quality,
    required bool noPlaylist,
    required String title,
    required String infoId,
  }) async {
    final id = await _m.invokeMethod<String>('download', {
      'url': url,
      'isAudio': isAudio,
      'quality': quality,
      'noPlaylist': noPlaylist,
      'title': title,
      'infoId': infoId,
    });
    return id!;
  }

  static Future<void> cancel(String id) => _m.invokeMethod('cancel', {'id': id});

  static Future<List<JobState>> getActive() async {
    final r = await _m.invokeMethod<List>('getActive');
    return (r ?? const [])
        .map((e) => JobState.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static Future<List<HistoryItem>> getHistory() async {
    final r = await _m.invokeMethod<List>('getHistory');
    return (r ?? const [])
        .map((e) => HistoryItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static Future<void> deleteHistory(String id, {required bool deleteFile}) =>
      _m.invokeMethod('deleteHistory', {'id': id, 'deleteFile': deleteFile});

  static Future<void> clearHistory({required bool deleteFiles}) =>
      _m.invokeMethod('clearHistory', {'deleteFiles': deleteFiles});

  static Future<bool> openFile(String uri, String mime) async =>
      (await _m.invokeMethod<bool>('openFile', {'uri': uri, 'mime': mime})) ?? false;

  static Future<String?> getSharedUrl() => _m.invokeMethod<String>('getSharedUrl');

  static Future<String> engineStatus() async =>
      (await _m.invokeMethod<String>('engineStatus')) ?? 'loading';

  static Future<String> engineVersion() async =>
      (await _m.invokeMethod<String>('engineVersion')) ?? '';

  /// Returns {status, version}.
  static Future<Map<String, dynamic>> updateEngine() async {
    final r = await _m
        .invokeMethod<Map>('updateEngine')
        .timeout(const Duration(seconds: 120));
    return Map<String, dynamic>.from(r!);
  }

  static Future<Map<String, dynamic>> getSettings() async {
    final r = await _m.invokeMethod<Map>('getSettings');
    return Map<String, dynamic>.from(r ?? const {});
  }

  static Future<void> setSetting(String key, Object? value) =>
      _m.invokeMethod('setSetting', {'key': key, 'value': value});

  static Future<int> cacheSize() async =>
      ((await _m.invokeMethod<num>('cacheSize')) ?? 0).toInt();

  static Future<int> clearCache() async =>
      ((await _m.invokeMethod<num>('clearCache')) ?? 0).toInt();

  static Future<void> requestNotifPermission() =>
      _m.invokeMethod('requestNotifPermission');
}
