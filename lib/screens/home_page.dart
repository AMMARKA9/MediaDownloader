import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../native.dart';
import '../palette.dart';
import '../state.dart';
import '../url_utils.dart';
import '../widgets/common.dart';
import '../widgets/job_card.dart';
import 'options_sheet.dart';

class HomePage extends StatefulWidget {
  final AppState state;
  final VoidCallback onShowAllJobs;

  const HomePage({super.key, required this.state, required this.onShowAllJobs});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _url = TextEditingController();
  bool _busy = false;

  AppState get st => widget.state;

  @override
  void initState() {
    super.initState();
    st.incomingUrl.addListener(_consumeIncoming);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeIncoming());
  }

  @override
  void dispose() {
    st.incomingUrl.removeListener(_consumeIncoming);
    _url.dispose();
    super.dispose();
  }

  void _consumeIncoming() {
    final u = st.incomingUrl.value;
    if (u == null || !mounted) return;
    st.incomingUrl.value = null;
    _setUrl(u);
  }

  void _setUrl(String raw) {
    final url = extractUrl(raw);
    setState(() => _url.text = url);
    st.prefetch(url);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isNotEmpty) _setUrl(t);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _onDownload() async {
    final url = extractUrl(_url.text.trim());
    if (!isUrl(url)) {
      _snack('يرجى إدخال رابط صحيح يبدأ بـ http');
      return;
    }
    FocusScope.of(context).unfocus();
    if (url != _url.text.trim()) setState(() => _url.text = url);

    if (st.s.ask) {
      final started = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => OptionsSheet(state: st, url: url),
      );
      if (started == true && mounted) _snack('بدأ التنزيل، تابعه من الأسفل');
      return;
    }

    // Quick mode: no options sheet, use the defaults from settings.
    setState(() => _busy = true);
    final noPl = hasListParam(url) && !defaultPlaylistMode(url);
    String title = url;
    String infoId = '';
    try {
      final info = await st.analyze(url, noPl);
      title = info.title;
      infoId = info.infoId;
    } catch (_) {}
    try {
      await st.startDownload(
        url: url,
        isAudio: st.s.defaultAudio,
        quality: st.s.quality,
        noPlaylist: noPl,
        title: title,
        infoId: infoId,
      );
      if (mounted) _snack('بدأ التنزيل، تابعه من الأسفل');
    } on PlatformException catch (e) {
      if (mounted) _snack(e.message ?? 'تعذر بدء التنزيل');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _engineBanner(Pal p) {
    final e = st.engine;
    if (e == 'ready') return const SizedBox.shrink();
    final isErr = e.startsWith('error');
    final text = isErr
        ? 'تعذر تشغيل محرك التنزيل: ${e.substring(6)}'
        : (e == 'updating'
            ? 'جاري تحديث المحرك لأحدث إصدار…'
            : 'جاري تهيئة المحرك… (أول تشغيل قد يستغرق دقيقة)');
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        color: p.surface2,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (isErr)
              Icon(Icons.error_outline_rounded, color: p.danger, size: 20)
            else
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
              ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: TextStyle(color: p.textDim, fontSize: 12))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final jobs = st.jobList.take(3).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            _engineBanner(p),
            SoftCard(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                      child: Icon(Icons.download_rounded, color: p.onPrimary, size: 28),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'الصق الرابط وابدأ',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'فيديو أو صوت من يوتيوب وتيك توك وإنستغرام وفيسبوك وإكس وغيرها، بدون إعلانات',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textDim, fontSize: 12.5, height: 1.5),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (v) {
                      _setUrl(v);
                      _onDownload();
                    },
                    style: TextStyle(color: p.text),
                    decoration: InputDecoration(
                      hintText: 'https://...',
                      hintStyle: TextStyle(color: p.textDim.withValues(alpha: 0.6)),
                      filled: true,
                      fillColor: p.surface2,
                      prefixIcon: Icon(Icons.link_rounded, color: p.textDim),
                      suffixIcon: _url.text.isEmpty
                          ? IconButton(
                              onPressed: _paste,
                              icon: Icon(Icons.content_paste_rounded, color: p.primary),
                              tooltip: 'لصق',
                            )
                          : IconButton(
                              onPressed: () => setState(_url.clear),
                              icon: Icon(Icons.close_rounded, color: p.textDim),
                              tooltip: 'مسح',
                            ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.primary, width: 1.4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  PrimaryButton(
                    label: 'تحميل',
                    icon: Icons.download_rounded,
                    loading: _busy,
                    onPressed: _busy ? null : _onDownload,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'التنزيلات الأخيرة',
                    style: TextStyle(color: p.textDim, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                if (st.jobs.length > 3)
                  TextButton(
                    onPressed: widget.onShowAllJobs,
                    child: Text('عرض الكل', style: TextStyle(color: p.primary)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (jobs.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(Icons.cloud_download_outlined, color: p.border, size: 46),
                    const SizedBox(height: 10),
                    Text('لا توجد تنزيلات جارية',
                        style: TextStyle(color: p.textDim, fontSize: 13)),
                  ],
                ),
              )
            else
              ...jobs.map((j) => JobCard(
                    key: ValueKey(j.id),
                    job: j,
                    onCancel: () => Native.cancel(j.id),
                    onDismiss: () => st.dismiss(j.id),
                  )),
          ],
        );
      },
    );
  }
}
