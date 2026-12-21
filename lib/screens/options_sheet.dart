import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../native.dart';
import '../palette.dart';
import '../state.dart';
import '../url_utils.dart';
import '../widgets/common.dart';

/// Bottom sheet shown when the user taps "تحميل": preview + type + quality.
class OptionsSheet extends StatefulWidget {
  final AppState state;
  final String url;

  const OptionsSheet({super.key, required this.state, required this.url});

  @override
  State<OptionsSheet> createState() => _OptionsSheetState();
}

class _OptionsSheetState extends State<OptionsSheet> {
  late bool _isAudio;
  late String _quality;
  late bool _playlistMode;

  MediaInfo? _info;
  bool _loading = true;
  String? _error;
  bool _starting = false;
  int _req = 0;

  bool get _hasList => hasListParam(widget.url);
  bool get _noPlaylist => _hasList && !_playlistMode;

  @override
  void initState() {
    super.initState();
    final s = widget.state.s;
    _isAudio = s.defaultAudio;
    _quality = s.quality;
    _playlistMode = defaultPlaylistMode(widget.url);
    _load();
  }

  List<String> get _qualityCodes {
    if (_isAudio) return kAudioQualities;
    final hs = (_info != null && _info!.heights.isNotEmpty)
        ? _info!.heights.map((h) => '$h').toList()
        : <String>['1080', '720', '480', '360'];
    return <String>['best', ...hs];
  }

  void _fixQuality() {
    final codes = _qualityCodes;
    if (!codes.contains(_quality)) {
      final want = _isAudio ? widget.state.s.defaultAudioQuality : widget.state.s.defaultQuality;
      _quality = codes.contains(want) ? want : codes.first;
    }
  }

  Future<void> _load() async {
    final my = ++_req;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await widget.state.analyze(widget.url, _noPlaylist);
      if (!mounted || my != _req) return;
      setState(() {
        _info = info;
        _loading = false;
        _fixQuality();
      });
    } on PlatformException catch (e) {
      if (!mounted || my != _req) return;
      setState(() {
        _loading = false;
        _error = e.message ?? 'تعذر تحليل الرابط';
      });
    } catch (_) {
      if (!mounted || my != _req) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحليل الرابط، تحقق من الاتصال';
      });
    }
  }

  Future<void> _start({required bool direct}) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final info = direct ? null : _info;
      await widget.state.startDownload(
        url: widget.url,
        isAudio: _isAudio,
        quality: _quality,
        noPlaylist: _noPlaylist,
        title: info?.title ?? widget.url,
        infoId: info?.infoId ?? '',
      );
      if (mounted) Navigator.pop(context, true);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.message ?? 'تعذر بدء التنزيل';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = 'تعذر بدء التنزيل';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final codes = _qualityCodes;
    final isList = _info?.isPlaylist ?? false;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _preview(p),
            if (_hasList) ...[
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                color: p.surface2,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('تنزيل قائمة التشغيل كاملة',
                      style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _playlistMode ? 'سيتم تنزيل كل عناصر القائمة' : 'هذا الفيديو فقط',
                    style: TextStyle(color: p.textDim, fontSize: 12),
                  ),
                  value: _playlistMode,
                  onChanged: (v) {
                    setState(() => _playlistMode = v);
                    _load();
                  },
                ),
              ),
            ],
            const SizedBox(height: 18),
            const SectionLabel('نوع التنزيل'),
            TwoWaySwitch(
              leftLabel: 'فيديو',
              leftIcon: Icons.videocam_rounded,
              rightLabel: 'صوت فقط',
              rightIcon: Icons.audiotrack_rounded,
              rightSelected: _isAudio,
              onChanged: (audio) => setState(() {
                _isAudio = audio;
                _fixQuality();
              }),
            ),
            const SizedBox(height: 18),
            const SectionLabel('الدقة / الجودة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: codes
                  .map((c) => ChoicePill(
                        label: qualityLabel(c),
                        selected: _quality == c,
                        onTap: () => setState(() => _quality = c),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 22),
            if (_error != null && !_loading) ...[
              Row(
                children: [
                  Expanded(
                    child: SoftOutlineButton(label: 'إعادة المحاولة', onPressed: _load),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: PrimaryButton(
                      label: 'تنزيل مباشرة',
                      icon: Icons.download_rounded,
                      loading: _starting,
                      onPressed: _starting ? null : () => _start(direct: true),
                    ),
                  ),
                ],
              ),
            ] else
              PrimaryButton(
                label: _loading
                    ? 'جاري تحليل الرابط…'
                    : (isList ? 'تنزيل القائمة (${_info!.count})' : 'بدء التنزيل'),
                icon: Icons.download_rounded,
                loading: _loading || _starting,
                onPressed: (_loading || _starting) ? null : () => _start(direct: false),
              ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                'يُحفظ في Download/MediaDownloader',
                style: TextStyle(color: p.textDim, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback(Pal p) => Container(
        color: p.surface2,
        child: Icon(Icons.movie_rounded, color: p.textDim),
      );

  Widget _preview(Pal p) {
    if (_loading) {
      return SoftCard(
        color: p.surface2,
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'جاري تحليل الرابط… قد يستغرق بضع ثوانٍ',
                style: TextStyle(color: p.textDim, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return SoftCard(
        color: p.surface2,
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: p.danger, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(_error!, style: TextStyle(color: p.text, fontSize: 13)),
            ),
          ],
        ),
      );
    }
    final i = _info!;
    final meta = <String>[
      if (i.uploader.isNotEmpty) i.uploader,
      if (i.isPlaylist) '${i.count} عنصر' else fmtDuration(i.duration),
    ].where((s) => s.isNotEmpty).join(' • ');
    return SoftCard(
      color: p.surface2,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 104,
              height: 70,
              child: i.thumbnail.isEmpty
                  ? _thumbFallback(p)
                  : Image.network(
                      i.thumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _thumbFallback(p),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 14),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(meta, style: TextStyle(color: p.textDim, fontSize: 12)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
