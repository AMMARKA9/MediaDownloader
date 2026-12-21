import 'package:flutter/material.dart';

import '../native.dart';
import '../palette.dart';
import '../state.dart';
import '../widgets/job_card.dart';

class JobsPage extends StatelessWidget {
  final AppState state;
  const JobsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final jobs = state.jobList;
        final hasFinished = jobs.any((j) => j.finished);
        if (jobs.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.downloading_rounded, color: p.border, size: 56),
                const SizedBox(height: 12),
                Text('لا توجد تنزيلات حالياً', style: TextStyle(color: p.textDim)),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            if (hasFinished)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: state.clearFinished,
                  icon: Icon(Icons.done_all_rounded, size: 18, color: p.primary),
                  label: Text('إخفاء المنتهية', style: TextStyle(color: p.primary)),
                ),
              ),
            ...jobs.map((j) => JobCard(
                  key: ValueKey(j.id),
                  job: j,
                  onCancel: () => Native.cancel(j.id),
                  onDismiss: () => state.dismiss(j.id),
                )),
          ],
        );
      },
    );
  }
}
