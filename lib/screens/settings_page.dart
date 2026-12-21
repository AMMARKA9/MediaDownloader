import 'package:flutter/material.dart';

import '../palette.dart';
import '../native.dart';
import '../state.dart';
import '../url_utils.dart';
import '../widgets/common.dart';

class SettingsPage extends StatefulWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _cache = -1;
  bool _clearing = false;

  AppState get st => widget.state;

  @override
  void initState() {
    super.initState();
    _loadCache();
  }

  Future<void> _loadCache() async {
    try {
      final c = await Native.cacheSize();
      if (mounted) setState(() => _cache = c);
    } catch (_) {}
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _clearCache() async {
    setState(() => _clearing = true);
    try {
      final freed = await Native.clearCache();
      _snack('تم مسح ${fmtBytes(freed)} من الذاكرة المؤقتة');
    } catch (_) {
      _snack('تعذر مسح الذاكرة المؤقتة');
    }
    await _loadCache();
    if (mounted) setState(() => _clearing = false);
  }

  Future<void> _update() async {
    final m = await st.updateEngine();
    if (mounted) _snack(m);
  }

  Widget _row(Pal p, String title, {String? subtitle, required Widget trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(subtitle,
                        style: TextStyle(color: p.textDim, fontSize: 12, height: 1.4)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
  }

  Widget _divider(Pal p) => Divider(height: 18, color: p.border);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final s = st.s;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            const SectionLabel('التنزيل'),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('النوع الافتراضي',
                      style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  TwoWaySwitch(
                    leftLabel: 'فيديو',
                    leftIcon: Icons.videocam_rounded,
                    rightLabel: 'صوت فقط',
                    rightIcon: Icons.audiotrack_rounded,
                    rightSelected: s.defaultAudio,
                    onChanged: (v) => st.setSetting('defaultAudio', v),
                  ),
                  _divider(p),
                  Text('جودة الفيديو الافتراضية',
                      style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kVideoQualities
                        .map((c) => ChoicePill(
                              label: qualityLabel(c),
                              selected: s.defaultQuality == c,
                              onTap: () => st.setSetting('defaultQuality', c),
                            ))
                        .toList(),
                  ),
                  _divider(p),
                  Text('جودة الصوت الافتراضية',
                      style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kAudioQualities
                        .map((c) => ChoicePill(
                              label: qualityLabel(c),
                              selected: s.defaultAudioQuality == c,
                              onTap: () => st.setSetting('defaultAudioQuality', c),
                            ))
                        .toList(),
                  ),
                  _divider(p),
                  _row(
                    p,
                    'عرض خيارات التنزيل كل مرة',
                    subtitle: 'عند الإيقاف يبدأ التنزيل مباشرة بالإعدادات الافتراضية',
                    trailing: Switch(
                      value: s.ask,
                      onChanged: (v) => st.setSetting('ask', v),
                    ),
                  ),
                  _divider(p),
                  Text('التنزيلات المتزامنة',
                      style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('عدد أكبر يستهلك الشبكة والبطارية أكثر',
                      style: TextStyle(color: p.textDim, fontSize: 12)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [1, 2, 3]
                        .map((n) => ChoicePill(
                              label: '$n',
                              selected: s.maxConcurrent == n,
                              onTap: () => st.setSetting('maxConcurrent', n),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const SectionLabel('المحرك'),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _row(
                    p,
                    'تحديث تلقائي',
                    subtitle: 'يتحقق من أحدث إصدار عند التشغيل مرة كل 24 ساعة',
                    trailing: Switch(
                      value: s.autoUpdate,
                      onChanged: (v) => st.setSetting('autoUpdate', v),
                    ),
                  ),
                  _divider(p),
                  _row(
                    p,
                    'إصدار yt-dlp',
                    subtitle: st.engineVersion.isEmpty ? 'غير معروف' : st.engineVersion,
                    trailing: st.updatingEngine
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
                          )
                        : TextButton(
                            onPressed: _update,
                            child: Text('تحديث الآن', style: TextStyle(color: p.primary)),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const SectionLabel('التخزين'),
            SoftCard(
              child: _row(
                p,
                'الذاكرة المؤقتة',
                subtitle: _cache < 0 ? 'جاري الحساب…' : fmtBytes(_cache),
                trailing: _clearing
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
                      )
                    : TextButton(
                        onPressed: _clearCache,
                        child: Text('مسح', style: TextStyle(color: p.primary)),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
