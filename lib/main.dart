import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'native.dart';
import 'screens/download_tab.dart';
import 'screens/history_tab.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.bgDeep,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  Native.init();
  runApp(const MediaDownloaderApp());
}

class MediaDownloaderApp extends StatelessWidget {
  const MediaDownloaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'محمّل الوسائط',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.bgDeep,
        primaryColor: AppColors.goldPrimary,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.goldPrimary,
          surface: AppColors.bgPrimary,
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final ValueNotifier<int> _historyTick = ValueNotifier<int>(0);

  @override
  void dispose() {
    _historyTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.3,
            colors: [AppColors.bgPrimary, AppColors.bgDeep],
          ),
        ),
        child: SafeArea(
          child: IndexedStack(
            index: _tab,
            children: [
              DownloadTab(onHistoryChanged: () => _historyTick.value++),
              HistoryTab(tick: _historyTick),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.bgDeep,
          border: Border(top: BorderSide(color: AppColors.goldBronze, width: 1)),
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: AppColors.bgDeep,
            indicatorColor: AppColors.goldPrimary,
            labelTextStyle: WidgetStateProperty.all(
              const TextStyle(color: AppColors.goldHighlight, fontSize: 12),
            ),
            iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
                  color: states.contains(WidgetState.selected)
                      ? AppColors.bgDeep
                      : AppColors.goldPrimary,
                )),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) {
              setState(() => _tab = i);
              if (i == 1) _historyTick.value++;
            },
            destinations: const [
              NavigationDestination(icon: Icon(Icons.download_rounded), label: 'تنزيل'),
              NavigationDestination(icon: Icon(Icons.history_rounded), label: 'السجل'),
            ],
          ),
        ),
      ),
    );
  }
}
