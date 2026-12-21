import 'dart:async';

import 'package:flutter/material.dart';

import '../native.dart';
import '../palette.dart';
import 'common.dart';

const List<String> _stages = ['engine', 'extract', 'download', 'merge', 'save'];
const Map<String, String> _stageLabel = {
  'engine': 'تهيئة',
  'extract': 'استخراج',
  'download': 'تنزيل',
  'merge': 'دمج',
  'save': 'حفظ',
};

class JobCard extends StatefulWidget {
  final JobState job;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;

  const JobCard({super.key, required this.job, required this.onCancel, required this.onDismiss});

  @override
  State<JobCard> createState() => _JobCardState();
}

class _JobCardState extends State<JobCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(JobCard old) {
    super.didUpdateWidget(old);
    _syncTimer();
  }

  void _syncTimer() {
    final running = !widget.job.finished && widget.job.startedAt > 0;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _tick != null) {
      _tick!.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _elapsed(JobState j) {
    if (j.startedAt <= 0) return '';
    final end = j.finished && j.endedAt > 0 ? j.endedAt : DateTime.now().millisecondsSinceEpoch;
    final s = ((end - j.startedAt) / 1000).round();
    if (s < 0) return '';
    final m = s ~/ 60;
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  Widget _stageRow(BuildContext context, JobState j) {
    final p = Pal.of(context);
    final cur = _stages.indexOf(j.stage);
    final children = <Widget>[];
    for (var i = 0; i < _stages.length; i++) {
      final done = cur > i;
      final active = cur == i;
      if (i > 0) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(Icons.chevron_left_rounded, size: 14, color: p.border),
        ));
      }
      children.add(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (done) Icon(Icons.check_rounded, size: 13, color: p.textDim),
          if (done) const SizedBox(width: 2),
          Text(
            _stageLabel[_stages[i]]!,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w700 : FontWeight.w400,
              color: active ? p.text : p.textDim.withValues(alpha: done ? 0.9 : 0.55),
            ),
          ),
        ],
      ));
    }
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: children);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final j = widget.job;
    final running = !j.finished;

    IconData icon = j.isAudio ? Icons.audiotrack_rounded : Icons.videocam_rounded;
    Color accent = p.textDim;
    if (j.state == 'done') {
      icon = Icons.check_circle_rounded;
      accent = p.primary;
    } else if (j.state == 'error') {
      icon = Icons.error_rounded;
      accent = p.danger;
    } else if (j.state == 'cancelled') {
      icon = Icons.cancel_rounded;
    }

    final elapsed = _elapsed(j);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
                    style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: running ? widget.onCancel : widget.onDismiss,
                  icon: Icon(
                    running ? Icons.stop_circle_outlined : Icons.close_rounded,
                    color: running ? p.danger : p.textDim,
                  ),
                  tooltip: running ? 'إلغاء' : 'إخفاء',
                ),
              ],
            ),
            if (running) ...[
              const SizedBox(height: 4),
              _stageRow(context, j),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: LinearProgressIndicator(
                  value: j.progress <= 0 ? null : j.progress,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(j.message, style: TextStyle(color: p.textDim, fontSize: 12)),
                  ),
                  if (elapsed.isNotEmpty)
                    Text('المدة $elapsed', style: TextStyle(color: p.textDim, fontSize: 12)),
                ],
              ),
            ),
            if (j.finished && j.timings.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(j.timings, style: TextStyle(color: p.textDim.withValues(alpha: 0.8), fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }
}
