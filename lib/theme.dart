import 'package:flutter/material.dart';

class AppColors {
  static const Color bgPrimary = Color(0xFF08241E); // الأخضر الداكن الأساسي
  static const Color bgDeep = Color(0xFF041612); // الظل العميق
  static const Color goldHighlight = Color(0xFFE3CFA0); // اللمعان الفاتح
  static const Color goldPrimary = Color(0xFFBFA26E); // الذهبي المتوسط
  static const Color goldBronze = Color(0xFF876E45); // الذهبي البرونزي
  static const Color goldShadow = Color(0xFF4A3A20); // الظل الداكن للذهب
}

BoxDecoration goldCard({bool recessed = false}) {
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: recessed
          ? const [AppColors.bgDeep, AppColors.bgPrimary]
          : const [AppColors.bgPrimary, AppColors.bgDeep],
    ),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(
      color: AppColors.goldBronze.withValues(alpha: 0.8),
      width: 1.4,
    ),
    boxShadow: const [
      BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 6)),
      BoxShadow(color: Color(0x22E3CFA0), blurRadius: 4, offset: Offset(0, -1)),
    ],
  );
}

const LinearGradient goldGradientV = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    AppColors.goldHighlight,
    AppColors.goldPrimary,
    AppColors.goldBronze,
    AppColors.goldShadow,
  ],
);

class GoldButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  const GoldButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: goldGradientV,
          boxShadow: const [
            BoxShadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 5)),
          ],
        ),
        child: ElevatedButton.icon(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          icon: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.bgDeep),
                )
              : Icon(icon, color: AppColors.bgDeep, size: 26),
          label: Text(
            label,
            style: const TextStyle(
              color: AppColors.bgDeep,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          color: AppColors.goldHighlight,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      );
}
