import 'package:flutter/material.dart';

import '../native.dart';
import '../theme.dart';

class HistoryTab extends StatefulWidget {
  final ValueNotifier<int> tick;
  const HistoryTab({super.key, required this.tick});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  List<HistoryItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.tick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await Native.getHistory();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtSize(int b) {
    if (b <= 0) return '';
    const u = ['B', 'KB', 'MB', 'GB'];
    double v = b.toDouble();
    int i = 0;
    while (v >= 1024 && i < u.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${u[i]}';
  }

  String _fmtDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${p(d.month)}/${p(d.day)}  ${p(d.hour)}:${p(d.minute)}';
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _open(HistoryItem it) async {
    final ok = await Native.openFile(it.uri, it.mime);
    if (!ok && mounted) _snack('تعذر فتح الملف (ربما تم حذفه أو لا يوجد تطبيق مناسب)');
  }

  Future<void> _delete(HistoryItem it, {required bool withFile}) async {
    await Native.deleteHistory(it.id, deleteFile: withFile);
    await _load();
  }

  Future<void> _clearAll() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: AppColors.bgPrimary,
          title: const Text('مسح السجل', style: TextStyle(color: AppColors.goldHighlight)),
          content: const Text(
            'هل تريد حذف الملفات المنزّلة من الجهاز أيضاً؟',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'log'),
              child: const Text('السجل فقط', style: TextStyle(color: AppColors.goldPrimary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'all'),
              child: const Text('السجل والملفات', style: TextStyle(color: Colors.redAccent)),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    await Native.clearHistory(deleteFiles: choice == 'all');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: goldCard(),
            child: Row(
              children: [
                const Icon(Icons.history_rounded, color: AppColors.goldPrimary),
                const SizedBox(width: 10),
                const Expanded(child: SectionTitle('سجل التنزيلات')),
                if (_items.isNotEmpty)
                  IconButton(
                    onPressed: _clearAll,
                    icon: const Icon(Icons.delete_sweep_rounded, color: AppColors.goldPrimary),
                    tooltip: 'مسح السجل',
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.goldPrimary))
              : _items.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد تنزيلات بعد',
                        style: TextStyle(color: Colors.white54),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      itemCount: _items.length,
                      itemBuilder: (_, i) => _tile(_items[i]),
                    ),
        ),
      ],
    );
  }

  Widget _tile(HistoryItem it) {
    final meta = [_fmtSize(it.size), _fmtDate(it.time)].where((s) => s.isNotEmpty).join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: goldCard(recessed: true),
      child: ListTile(
        onTap: () => _open(it),
        leading: Icon(
          it.isAudio ? Icons.audiotrack_rounded : Icons.play_circle_rounded,
          color: AppColors.goldPrimary,
          size: 30,
        ),
        title: Text(
          it.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppColors.goldHighlight,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        subtitle: Text(meta, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        trailing: PopupMenuButton<String>(
          color: AppColors.bgPrimary,
          icon: const Icon(Icons.more_vert_rounded, color: AppColors.goldBronze),
          onSelected: (v) {
            if (v == 'open') _open(it);
            if (v == 'log') _delete(it, withFile: false);
            if (v == 'file') _delete(it, withFile: true);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'open', child: Text('فتح')),
            PopupMenuItem(value: 'log', child: Text('إزالة من السجل')),
            PopupMenuItem(value: 'file', child: Text('حذف الملف')),
          ],
        ),
      ),
    );
  }
}
