import 'package:flutter/material.dart';
import '../theme/kaal_colors.dart';
import '../theme/kaal_shape.dart';
import '../theme/kaal_theme.dart';
import '../l10n/now.dart';

class AiNudgeCard extends StatelessWidget {
  final String message;
  final String ctaLabel;
  final VoidCallback? onCta;
  final VoidCallback? onDismiss;

  const AiNudgeCard({
    super.key,
    required this.message,
    required this.ctaLabel,
    this.onCta,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KaalTheme.of(context).colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: colors.surf,
        borderRadius: KaalShape.card,
        border: Border.all(width: 0.5, color: colors.bdr),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                trNow("✨ TASKERA AI"),
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: colors.textOrPlain(KaalColors.acc2),
                ),
              ),
              const Spacer(),
              if (onDismiss != null)
                Semantics(button: true, label: trNow('Dismiss'), child: GestureDetector(
                  onTap: onDismiss,
                  child: Icon(Icons.close, size: 16, color: colors.ink3),
                )),
            ],
          ),
          SizedBox(height: 6),
          Text(
            message,
            style: TextStyle(
              fontFamily: KaalTheme.of(context).fontFamily,
              fontSize: 13,
              color: colors.ink2,
              height: 1.4,
            ),
          ),
          SizedBox(height: 10),
          Semantics(button: true, child: GestureDetector(
            onTap: onCta,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: KaalColors.accBg,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  width: 0.5,
                  color: const Color(0x330A84FF),
                ),
              ),
              child: Text(
                ctaLabel,
                style: TextStyle(
                  fontFamily: KaalTheme.of(context).fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.textOrPlain(KaalColors.acc),
                ),
              ),
            ),
          )),
        ],
      ),
    );
  }
}
