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

  MediaInfo({
    required this.title,
    required this.thumbnail,
    required this.uploader,
    required this.duration,
    required this.isPlaylist,
    required this.count,
    required this.heights,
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
      );
}

class JobState {
  final String id;
  final String title;
  final String state; // queued | running | done | error | cancelled
  final double progress;
  final String message;
  final bool isAudio;

  JobState({
    required this.id,
    required this.title,
    required this.state,
    required this.progress,
    required this.message,
    required this.isAudio,
  });

  bool get finished => state == 'done' || state == 'error' || state == 'cancelled';

  factory JobState.fromMap(Map<String, dynamic> m) => JobState(
        id: m['id'] as String,
        title: (m['title'] ?? '') as String,
        state: (m['state'] ?? 'queued') as String,
        progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
        message: (m['message'] ?? '') as String,
        isAudio: (m['isAudio'] ?? false) as bool,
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
  }) async {
    final id = await _m.invokeMethod<String>('download', {
      'url': url,
      'isAudio': isAudio,
      'quality': quality,
      'noPlaylist': noPlaylist,
      'title': title,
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

  static Future<void> requestNotifPermission() =>
      _m.invokeMethod('requestNotifPermission');
}
