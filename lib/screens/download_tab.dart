import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../native.dart';
import '../theme.dart';

class _Q {
  final String code;
  final String label;
  const _Q(this.code, this.label);
}

class DownloadTab extends StatefulWidget {
  final VoidCallback onHistoryChanged;
  const DownloadTab({super.key, required this.onHistoryChanged});

  @override
  State<DownloadTab> createState() => _DownloadTabState();
}

class _DownloadTabState extends State<DownloadTab> {
  final TextEditingController _url = TextEditingController();
  final Map<String, JobState> _jobs = <String, JobState>{};

  bool _isAudio = false;
  String _quality = 'best';
  bool _playlistMode = true;

  bool _analyzing = false;
  int _reqId = 0;
  MediaInfo? _info;
  String? _error;
  String _engine = 'loading';

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _engineTimer;

  static const List<_Q> _audioQualities = [
    _Q('mp3_320', 'MP3 · 320kbps'),
    _Q('mp3_192', 'MP3 · 192kbps'),
    _Q('mp3_128', 'MP3 · 128kbps'),
    _Q('m4a', 'M4A · أفضل جودة'),
  ];

  @override
  void initState() {
    super.initState();
    Native.onSharedUrl = _setUrl;
    _sub = Native.events().listen(_onEvent);
    Native.requestNotifPermission();
    Native.getSharedUrl().then((u) {
      if (u != null && u.isNotEmpty) _setUrl(u);
    });
    Native.getActive().then((list) {
      if (!mounted) return;
      setState(() {
        for (final j in list) {
          _jobs[j.id] = j;
        }
      });
    });
    _pollEngine();
    _engineTimer = Timer.periodic(const Duration(seconds: 1), (_) => _pollEngine());
  }

  @override
  void dispose() {
    Native.onSharedUrl = null;
    _sub?.cancel();
    _engineTimer?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _pollEngine() async {
    try {
      final s = await Native.engineStatus();
      if (!mounted) return;
      if (s != _engine) setState(() => _engine = s);
      if (s != 'loading') _engineTimer?.cancel();
    } catch (_) {}
  }

  void _onEvent(Map<String, dynamic> e) {
    final j = JobState.fromMap(e);
    if (!mounted) return;
    setState(() => _jobs[j.id] = j);
    if (j.state == 'done') widget.onHistoryChanged();
  }

  // ----------------------------------------------------------------- helpers

  bool _isUrl(String s) => s.startsWith('http://') || s.startsWith('https://');

  Uri? _parse(String s) => Uri.tryParse(s);

  bool _hasList(String url) => _parse(url)?.queryParameters.containsKey('list') ?? false;

  bool _singleVideoHint(String url) {
    final u = _parse(url);
    if (u == null) return false;
    return u.host.contains('youtu.be') || u.queryParameters.containsKey('v');
  }

  bool _noPlaylist(String url) => _hasList(url) && !_playlistMode;

  String _fmtDuration(int s) {
    if (s <= 0) return '';
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
  }

  List<_Q> get _qualities {
    if (_isAudio) return _audioQualities;
    final hs = (_info != null && _info!.heights.isNotEmpty)
        ? _info!.heights
        : <int>[1080, 720, 480, 360];
    return <_Q>[
      const _Q('best', 'أفضل جودة'),
      ...hs.map((h) => _Q('$h', '${h}p')),
    ];
  }

  void _fixQuality() {
    final codes = _qualities.map((q) => q.code).toList();
    if (!codes.contains(_quality)) _quality = codes.first;
  }

  // ----------------------------------------------------------------- actions

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isNotEmpty) _setUrl(t);
  }

  void _setUrl(String raw) {
    final m = RegExp(r'https?://\S+').firstMatch(raw);
    final url = m != null ? m.group(0)! : raw.trim();
    setState(() {
      _url.text = url;
      _playlistMode = !_singleVideoHint(url);
      _info = null;
      _error = null;
    });
    _analyze();
  }

  Future<void> _analyze() async {
    final url = _url.text.trim();
    if (!_isUrl(url)) {
      setState(() => _error = 'يرجى إدخال رابط صحيح يبدأ بـ http');
      return;
    }
    final my = ++_reqId;
    setState(() {
      _analyzing = true;
      _error = null;
    });
    try {
      final info = await Native.analyze(url, noPlaylist: _noPlaylist(url));
      if (!mounted || my != _reqId) return;
      setState(() {
        _info = info;
        _analyzing = false;
        _fixQuality();
      });
    } on PlatformException catch (e) {
      if (!mounted || my != _reqId) return;
      setState(() {
        _analyzing = false;
        _error = e.message ?? 'تعذر تحليل الرابط';
      });
    } catch (e) {
      if (!mounted || my != _reqId) return;
      setState(() {
        _analyzing = false;
        _error = 'تعذر تحليل الرابط';
      });
    }
  }

  Future<void> _start() async {
    final url = _url.text.trim();
    if (!_isUrl(url)) {
      setState(() => _error = 'يرجى إدخال رابط صحيح أولاً');
      return;
    }
    try {
      final id = await Native.download(
        url: url,
        isAudio: _isAudio,
        quality: _quality,
        noPlaylist: _noPlaylist(url),
        title: _info?.title ?? url,
      );
      if (!mounted) return;
      setState(() {
        _jobs.putIfAbsent(
          id,
          () => JobState(
            id: id,
            title: _info?.title ?? url,
            state: 'queued',
            progress: 0,
            message: 'في قائمة الانتظار',
            isAudio: _isAudio,
          ),
        );
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? 'تعذر بدء التنزيل');
    }
  }

  // ---------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final url = _url.text.trim();
    final canDownload = _isUrl(url) && _engine != 'loading';
    final jobs = _jobs.values.toList().reversed.toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          if (_engine != 'ready') ...[
            const SizedBox(height: 14),
            _engineBanner(),
          ],
          const SizedBox(height: 18),
          _urlCard(),
          if (_analyzing || _info != null || _error != null) ...[
            const SizedBox(height: 14),
            _previewCard(),
          ],
          if (_hasList(url)) ...[
            const SizedBox(height: 14),
            _playlistCard(),
          ],
          const SizedBox(height: 14),
          _typeCard(),
          const SizedBox(height: 14),
          _qualityCard(),
          const SizedBox(height: 22),
          GoldButton(
            label: 'بدء التنزيل الآن',
            icon: Icons.download_rounded,
            onPressed: canDownload ? _start : null,
          ),
          if (jobs.isNotEmpty) ...[
            const SizedBox(height: 22),
            const SectionTitle('التنزيلات'),
            const SizedBox(height: 10),
            ...jobs.map(_jobCard),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      decoration: goldCard(),
      child: Column(
        children: [
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [AppColors.goldHighlight, AppColors.goldPrimary, AppColors.goldBronze],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(bounds),
            child: const Text(
              'محمّل الوسائط',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'يوتيوب • تيك توك • إنستغرام • فيسبوك • إكس وأكثر • بدون إعلانات',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.goldHighlight),
          ),
        ],
      ),
    );
  }

  Widget _engineBanner() {
    final isErr = _engine.startsWith('error');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: goldCard(recessed: true),
      child: Row(
        children: [
          if (!isErr)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.goldPrimary),
            )
          else
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isErr
                  ? 'تعذر تشغيل محرك التنزيل: ${_engine.substring(6)}'
                  : 'جاري تهيئة المحرك… (أول تشغيل قد يستغرق دقيقة)',
              style: const TextStyle(color: AppColors.goldHighlight, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _urlCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: goldCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('رابط الفيديو أو الصوت'),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppColors.bgDeep,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.goldBronze, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      _playlistMode = !_singleVideoHint(_url.text.trim());
                      _analyze();
                    },
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'الصق الرابط هنا...',
                      hintStyle: TextStyle(color: Colors.white38),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                ),
                if (_url.text.isNotEmpty)
                  IconButton(
                    onPressed: () => setState(() {
                      _url.clear();
                      _info = null;
                      _error = null;
                      _analyzing = false;
                      _reqId++;
                    }),
                    icon: const Icon(Icons.close_rounded, color: AppColors.goldBronze),
                    tooltip: 'مسح',
                  ),
                IconButton(
                  onPressed: _paste,
                  icon: const Icon(Icons.paste_rounded, color: AppColors.goldPrimary),
                  tooltip: 'لصق',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewCard() {
    Widget body;
    if (_analyzing) {
      body = const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.goldPrimary),
          ),
          SizedBox(width: 12),
          Text('جاري تحليل الرابط…', style: TextStyle(color: AppColors.goldHighlight)),
        ],
      );
    } else if (_error != null) {
      body = Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_error!, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
          IconButton(
            onPressed: _analyze,
            icon: const Icon(Icons.refresh_rounded, color: AppColors.goldPrimary),
            tooltip: 'إعادة المحاولة',
          ),
        ],
      );
    } else {
      final i = _info!;
      final meta = <String>[
        if (i.uploader.isNotEmpty) i.uploader,
        if (i.isPlaylist) '${i.count} عنصر' else _fmtDuration(i.duration),
      ].where((s) => s.isNotEmpty).join(' • ');
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 96,
              height: 64,
              child: i.thumbnail.isEmpty
                  ? Container(
                      color: AppColors.bgDeep,
                      child: const Icon(Icons.movie_rounded, color: AppColors.goldBronze),
                    )
                  : Image.network(
                      i.thumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.bgDeep,
                        child: const Icon(Icons.movie_rounded, color: AppColors.goldBronze),
                      ),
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
                  style: const TextStyle(
                    color: AppColors.goldHighlight,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(meta, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ],
            ),
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: goldCard(recessed: true),
      child: body,
    );
  }

  Widget _playlistCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: goldCard(),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeColor: AppColors.goldPrimary,
        title: const Text(
          'تنزيل قائمة التشغيل كاملة',
          style: TextStyle(color: AppColors.goldHighlight, fontSize: 14, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          _playlistMode ? 'سيتم تنزيل كل عناصر القائمة' : 'سيتم تنزيل هذا الفيديو فقط',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        value: _playlistMode,
        onChanged: (v) {
          setState(() => _playlistMode = v);
          _analyze();
        },
      ),
    );
  }

  Widget _typeCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: goldCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('نوع التنزيل'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _modeButton(
                  label: 'فيديو (MP4)',
                  icon: Icons.videocam_rounded,
                  selected: !_isAudio,
                  onTap: () => setState(() {
                    _isAudio = false;
                    _fixQuality();
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _modeButton(
                  label: 'صوت فقط',
                  icon: Icons.audiotrack_rounded,
                  selected: _isAudio,
                  onTap: () => setState(() {
                    _isAudio = true;
                    _quality = _audioQualities.first.code;
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _qualityCard() {
    final qs = _qualities;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: goldCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('اختيار الدقة / الجودة'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: qs.map((q) {
              final sel = _quality == q.code;
              return ChoiceChip(
                label: Text(
                  q.label,
                  style: TextStyle(
                    color: sel ? AppColors.bgDeep : AppColors.goldHighlight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                showCheckmark: false,
                selected: sel,
                selectedColor: AppColors.goldPrimary,
                backgroundColor: AppColors.bgDeep,
                side: BorderSide(color: sel ? AppColors.goldHighlight : AppColors.goldBronze),
                onSelected: (_) => setState(() => _quality = q.code),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _modeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: selected
              ? const LinearGradient(
                  colors: [AppColors.goldHighlight, AppColors.goldPrimary, AppColors.goldBronze],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                )
              : null,
          color: selected ? null : AppColors.bgDeep,
          border: Border.all(
            color: selected ? AppColors.goldHighlight : AppColors.goldBronze,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: selected ? AppColors.bgDeep : AppColors.goldPrimary),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.bgDeep : AppColors.goldHighlight,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _jobCard(JobState j) {
    final running = j.state == 'running' || j.state == 'queued';
    Color accent = AppColors.goldPrimary;
    IconData icon = j.isAudio ? Icons.audiotrack_rounded : Icons.videocam_rounded;
    if (j.state == 'done') {
      accent = Colors.lightGreenAccent;
      icon = Icons.check_circle_rounded;
    } else if (j.state == 'error') {
      accent = Colors.redAccent;
      icon = Icons.error_rounded;
    } else if (j.state == 'cancelled') {
      accent = Colors.white38;
      icon = Icons.cancel_rounded;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: goldCard(recessed: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  j.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.goldHighlight,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              if (running)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Native.cancel(j.id),
                  icon: const Icon(Icons.stop_circle_outlined, color: Colors.redAccent),
                  tooltip: 'إلغاء',
                )
              else
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _jobs.remove(j.id)),
                  icon: const Icon(Icons.close_rounded, color: Colors.white38),
                  tooltip: 'إخفاء',
                ),
            ],
          ),
          if (running) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: j.progress <= 0 ? null : j.progress,
              backgroundColor: AppColors.bgPrimary,
              color: AppColors.goldPrimary,
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
            ),
          ],
          const SizedBox(height: 8),
          Text(j.message, style: const TextStyle(color: Colors.white60, fontSize: 12)),
        ],
      ),
    );
  }
}
