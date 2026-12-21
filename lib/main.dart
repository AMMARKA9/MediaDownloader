import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native.dart';
import 'palette.dart';
import 'screens/help_page.dart';
import 'screens/history_page.dart';
import 'screens/home_page.dart';
import 'screens/jobs_page.dart';
import 'screens/settings_page.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Native.init();
  final state = AppState();
  await state.init();
  runApp(MediaDownloaderApp(state: state));
}

class MediaDownloaderApp extends StatelessWidget {
  final AppState state;
  const MediaDownloaderApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: state.themeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'محمّل الوسائط',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Pal.light),
          darkTheme: buildTheme(Pal.darkPal),
          themeMode: mode,
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: Shell(state: state),
        );
      },
    );
  }
}

class Shell extends StatefulWidget {
  final AppState state;
  const Shell({super.key, required this.state});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _page = 0;
  bool _drawerOpen = false;

  static const List<String> _titles = [
    'محمّل الوسائط',
    'التنزيلات الجارية',
    'السجل',
    'الإعدادات',
    'المنصات وطريقة الاستخدام',
  ];

  AppState get st => widget.state;

  @override
  void initState() {
    super.initState();
    st.incomingUrl.addListener(_onIncoming);
  }

  @override
  void dispose() {
    st.incomingUrl.removeListener(_onIncoming);
    super.dispose();
  }

  // A link arrived from the system Share sheet: go to the home page (it consumes the URL).
  void _onIncoming() {
    if (st.incomingUrl.value != null && _page != 0) {
      setState(() => _page = 0);
    }
  }

  void _go(int i) {
    Navigator.pop(context);
    setState(() => _page = i);
  }

  Future<void> _updateEngine() async {
    Navigator.pop(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('جاري تحديث المحرك…')));
    final m = await st.updateEngine();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Widget _drawerItem(Pal p, IconData icon, String label, int page, {int badge = 0}) {
    final selected = _page == page;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        onTap: () => _go(page),
        selected: selected,
        selectedTileColor: p.surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(icon, color: selected ? p.primary : p.textDim),
        title: Text(
          label,
          style: TextStyle(
            color: p.text,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 14,
          ),
        ),
        trailing: badge > 0
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badge',
                  style: TextStyle(color: p.onAccent, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final p = Pal.of(context);
    return Drawer(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: st,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                        child: Icon(Icons.download_rounded, color: p.onPrimary, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('محمّل الوسائط',
                              style: TextStyle(
                                  color: p.text, fontSize: 17, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('بدون إعلانات', style: TextStyle(color: p.textDim, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
                _drawerItem(p, Icons.download_rounded, 'الرئيسية', 0),
                _drawerItem(p, Icons.downloading_rounded, 'التنزيلات الجارية', 1,
                    badge: st.activeCount),
                _drawerItem(p, Icons.history_rounded, 'السجل', 2),
                _drawerItem(p, Icons.settings_rounded, 'الإعدادات', 3),
                _drawerItem(p, Icons.help_outline_rounded, 'المنصات وطريقة الاستخدام', 4),
                Divider(height: 28, indent: 20, endIndent: 20, color: p.border),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text('الوضع',
                      style: TextStyle(
                          color: p.textDim, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ValueListenableBuilder<ThemeMode>(
                    valueListenable: st.themeMode,
                    builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        foregroundColor: p.text,
                        selectedForegroundColor: p.onPrimary,
                        selectedBackgroundColor: p.primary,
                        side: BorderSide(color: p.border),
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, label: Text('فاتح')),
                        ButtonSegment(value: ThemeMode.dark, label: Text('داكن')),
                        ButtonSegment(value: ThemeMode.system, label: Text('تلقائي')),
                      ],
                      selected: {mode},
                      onSelectionChanged: (v) => st.setTheme(v.first),
                    ),
                  ),
                ),
                Divider(height: 28, indent: 20, endIndent: 20, color: p.border),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  child: ListTile(
                    onTap: st.updatingEngine ? null : _updateEngine,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: Icon(Icons.system_update_alt_rounded, color: p.textDim),
                    title: Text('تحديث المحرك',
                        style: TextStyle(
                            color: p.text, fontSize: 14, fontWeight: FontWeight.w500)),
                    subtitle: Text(
                      st.engineVersion.isEmpty ? 'yt-dlp' : 'yt-dlp ${st.engineVersion}',
                      style: TextStyle(color: p.textDim, fontSize: 12),
                    ),
                    trailing: st.updatingEngine
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.primary),
                          )
                        : null,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final overlay = p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: p.bg,
      ),
      child: PopScope(
        canPop: _page == 0 || _drawerOpen,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) setState(() => _page = 0);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(_titles[_page])),
          drawer: _buildDrawer(context),
          onDrawerChanged: (open) => _drawerOpen = open,
          body: SafeArea(
            top: false,
            child: IndexedStack(
              index: _page,
              children: [
                HomePage(state: st, onShowAllJobs: () => setState(() => _page = 1)),
                JobsPage(state: st),
                HistoryPage(state: st),
                SettingsPage(state: st),
                const HelpPage(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
