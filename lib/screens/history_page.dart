import 'package:flutter/material.dart';

import '../native.dart';
import '../palette.dart';
import '../state.dart';
import '../url_utils.dart';
import '../widgets/common.dart';

class HistoryPage extends StatefulWidget {
  final AppState state;
  const HistoryPage({super.key, required this.state});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<HistoryItem> _items = [];
  bool _loading = true;
  int _lastTick = -1;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (widget.state.historyTick != _lastTick) _load();
  }

  Future<void> _load() async {
    _lastTick = widget.state.historyTick;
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

  String _fmtDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${p2(d.month)}/${p2(d.day)}  ${p2(d.hour)}:${p2(d.minute)}';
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
    final p = Pal.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('مسح السجل', style: TextStyle(color: p.text)),
        content: Text('هل تريد حذف الملفات المنزّلة من الجهاز أيضاً؟',
            style: TextStyle(color: p.textDim)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('إلغاء', style: TextStyle(color: p.textDim)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'log'),
            child: Text('السجل فقط', style: TextStyle(color: p.primary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: Text('السجل والملفات', style: TextStyle(color: p.danger)),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await Native.clearHistory(deleteFiles: choice == 'all');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: p.primary));
    }
    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, color: p.border, size: 56),
            const SizedBox(height: 12),
            Text('لا توجد تنزيلات بعد', style: TextStyle(color: p.textDim)),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: _clearAll,
            icon: Icon(Icons.delete_sweep_rounded, size: 18, color: p.primary),
            label: Text('مسح السجل', style: TextStyle(color: p.primary)),
          ),
        ),
        ..._items.map(_tile),
      ],
    );
  }

  Widget _tile(HistoryItem it) {
    final p = Pal.of(context);
    final meta = [
      it.size > 0 ? fmtBytes(it.size) : '',
      _fmtDate(it.time),
    ].where((s) => s.isNotEmpty).join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          onTap: () => _open(it),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
            child: Icon(
              it.isAudio ? Icons.audiotrack_rounded : Icons.play_arrow_rounded,
              color: p.primary,
            ),
          ),
          title: Text(
            it.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13.5),
          ),
          subtitle: Text(meta, style: TextStyle(color: p.textDim, fontSize: 11.5)),
          trailing: PopupMenuButton<String>(
            color: p.surface,
            surfaceTintColor: Colors.transparent,
            icon: Icon(Icons.more_vert_rounded, color: p.textDim),
            onSelected: (v) {
              if (v == 'open') _open(it);
              if (v == 'log') _delete(it, withFile: false);
              if (v == 'file') _delete(it, withFile: true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'open', child: Text('فتح', style: TextStyle(color: p.text))),
              PopupMenuItem(
                  value: 'log', child: Text('إزالة من السجل', style: TextStyle(color: p.text))),
              PopupMenuItem(
                  value: 'file', child: Text('حذف الملف', style: TextStyle(color: p.danger))),
            ],
          ),
        ),
      ),
    );
  }
}
