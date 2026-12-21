import 'package:flutter/material.dart';

import '../palette.dart';
import '../widgets/common.dart';

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static const List<String> _platforms = [
    'يوتيوب',
    'تيك توك',
    'إنستغرام',
    'فيسبوك',
    'إكس (تويتر)',
    'ريديت',
    'فيميو',
    'ساوند كلاود',
    'بنترست',
    'تويتش',
    'ديلي موشن',
    'وأكثر من 1000 موقع',
  ];

  static const List<String> _steps = [
    'انسخ رابط الفيديو أو الصوت من أي تطبيق.',
    'الصقه في الصفحة الرئيسية ثم اضغط «تحميل».',
    'اختر النوع (فيديو أو صوت) والدقة من النافذة التي تظهر.',
    'تابع التقدم من الصفحة الرئيسية أو من الإشعار.',
    'تجد الملفات في Download/MediaDownloader وفي صفحة السجل.',
  ];

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        const SectionLabel('طريقة الاستخدام'),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: i == _steps.length - 1 ? 0 : 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                              color: p.onAccent, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(_steps[i],
                            style: TextStyle(color: p.text, fontSize: 13.5, height: 1.5)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionLabel('المشاركة السريعة'),
        SoftCard(
          child: Text(
            'من أي تطبيق اضغط «مشاركة» ثم اختر «محمّل الوسائط»، وسيُلصق الرابط ويُحلَّل تلقائياً.',
            style: TextStyle(color: p.text, fontSize: 13.5, height: 1.6),
          ),
        ),
        const SizedBox(height: 22),
        const SectionLabel('المنصات المدعومة'),
        SoftCard(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _platforms
                .map((t) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(t, style: TextStyle(color: p.text, fontSize: 12.5)),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 22),
        const SectionLabel('ملاحظات'),
        SoftCard(
          child: Text(
            '• المحتوى الخاص أو الذي يتطلب تسجيل الدخول غير مدعوم.\n'
            '• إن توقف التنزيل من موقع ما، حدّث المحرك من القائمة الجانبية.\n'
            '• استخدم التطبيق لمحتواك أو المحتوى المسموح بتنزيله فقط.',
            style: TextStyle(color: p.textDim, fontSize: 13, height: 1.8),
          ),
        ),
      ],
    );
  }
}
