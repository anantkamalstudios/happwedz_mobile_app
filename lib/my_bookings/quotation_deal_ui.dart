import 'package:flutter/material.dart';

import '../core/core.dart';
import 'booking_status.dart' show StatusTone, StatusToneStyle;

/// Shared pieces of the two boxes in an expanded quotation card. They follow
/// the web's `.hw-bk-negotiate*` styles: a soft blush panel, white rounds
/// with a pill badge, muted notes and a tinted block for the vendor's words.

/// The blush panel with its title ("Price Conversation", "Paying the vendor").
class DealBox extends StatelessWidget {
  const DealBox({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.blush,
        border: Border.all(color: AppColors.blushDeep),
        borderRadius: AppRadii.rMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: AppText.bodyStrong),
          for (final child in children) ...[
            const SizedBox(height: AppSpacing.sm),
            child,
          ],
        ],
      ),
    );
  }
}

/// One round of the conversation, or one recorded payment.
class DealRound extends StatelessWidget {
  const DealRound({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.blushDeep),
        borderRadius: AppRadii.rSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs + 2),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// The bold line of a round with its status pill beside it, wrapping under
/// it on a narrow card.
class DealRoundHead extends StatelessWidget {
  const DealRoundHead({
    super.key,
    required this.title,
    required this.badge,
    required this.tone,
  });

  final String title;
  final String badge;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          title,
          style: AppText.bodySm.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        DealBadge(text: badge, tone: tone),
      ],
    );
  }
}

class DealBadge extends StatelessWidget {
  const DealBadge({super.key, required this.text, required this.tone});

  final String text;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final color = tone.color;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadii.rPill,
      ),
      child: Text(
        text,
        style: AppText.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A muted line of explanation; red when [error].
class DealNote extends StatelessWidget {
  const DealNote(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppText.bodySm.copyWith(
        color: error ? AppColors.error : AppColors.textSecondary,
        height: 1.5,
      ),
    );
  }
}

/// Free text someone wrote. [tinted] gives it the vendor-side block; [from]
/// is the small caps label above it ("VENDOR REPLIED:").
class DealMessage extends StatelessWidget {
  const DealMessage(this.text, {super.key, this.from, this.tinted = false});

  final String text;
  final String? from;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (from != null) ...[DealLabel(from!), const SizedBox(height: 2)],
        Text(
          text,
          style: AppText.bodySm.copyWith(
            color: AppColors.textSecondary,
            height: 1.5,
          ),
        ),
      ],
    );
    if (!tinted) return body;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.pinkSurface.withValues(alpha: 0.5),
        borderRadius: AppRadii.rSm,
      ),
      child: body,
    );
  }
}

/// Small uppercase label (web `.hw-bk-negotiate-from`).
class DealLabel extends StatelessWidget {
  const DealLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: AppText.caption.copyWith(
        color: AppColors.textTertiary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        fontSize: 10.5,
      ),
    );
  }
}

/// A row of small buttons that wraps on a narrow card.
class DealActions extends StatelessWidget {
  const DealActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: children,
      ),
    );
  }
}

/// Small primary button sized to its label, for [DealActions].
Widget dealPrimaryButton({
  required String label,
  required VoidCallback? onPressed,
  IconData? icon,
}) => PremiumButton(
  label: label,
  icon: icon,
  size: PremiumButtonSize.small,
  expanded: false,
  onPressed: onPressed,
);

/// Small outlined button sized to its label, for [DealActions].
Widget dealGhostButton({
  required String label,
  required VoidCallback? onPressed,
  IconData? icon,
}) => PremiumButton.outlined(
  label: label,
  icon: icon,
  size: PremiumButtonSize.small,
  expanded: false,
  onPressed: onPressed,
);

/// "Loading…", as the web's boxes show it.
class DealLoading extends StatelessWidget {
  const DealLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Loading…',
          style: AppText.bodySm.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

/// The load error with its "Try again" link.
class DealLoadError extends StatelessWidget {
  const DealLoadError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DealNote(message, error: true),
        PremiumButton.text(
          label: 'Try again',
          size: PremiumButtonSize.small,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
