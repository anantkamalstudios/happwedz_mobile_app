/// Small pieces shared by the e-invite catalogue, share and video screens —
/// the app's take on the website's `eiv-chip-btn`, `CardPicker`,
/// `StepHeader` and price tags.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/core.dart';
import '../data/einvite_design.dart';
import '../data/einvite_share_models.dart';

/// A compact outlined action (`eiv-chip-btn`).
class EinviteChipButton extends StatelessWidget {
  const EinviteChipButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.color,
    this.tooltip,
    this.filled = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? color;
  final String? tooltip;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = onPressed == null
        ? AppColors.textTertiary
        : (filled ? Colors.white : (color ?? AppColors.textPrimary));
    final button = Material(
      color: filled
          ? (onPressed == null
                ? AppColors.divider
                : (color ?? AppColors.primary))
          : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.rPill,
        side: filled
            ? BorderSide.none
            : BorderSide(
                color: color?.withValues(alpha: 0.5) ?? AppColors.border,
              ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                if (label.isNotEmpty) const SizedBox(width: AppSpacing.xs),
              ],
              if (label.isNotEmpty)
                Text(label, style: AppText.labelSm.copyWith(color: fg)),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Checkboxes for the cards (functions) a link or message includes
/// (`CardPicker`). [selected] holds page ids.
class EinviteCardPicker extends StatelessWidget {
  const EinviteCardPicker({
    super.key,
    required this.pages,
    required this.selected,
    required this.onChanged,
  });

  final List<EinvitePage> pages;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (var i = 0; i < pages.length; i++)
          FilterChip(
            label: Text(einvitePageTitle(pages[i], i)),
            selected: selected.contains(pages[i].id),
            // FilterChip ignores the theme's white selected label, which left
            // pink text on the pink selected chip.
            labelStyle: AppText.labelSm.copyWith(
              color: selected.contains(pages[i].id)
                  ? Colors.white
                  : AppColors.textPrimary,
            ),
            checkmarkColor: Colors.white,
            onSelected: (on) {
              final id = pages[i].id;
              onChanged(
                on
                    ? [...selected, id]
                    : selected.where((v) => v != id).toList(),
              );
            },
          ),
      ],
    );
  }
}

/// Choose Video → Enter Details → Complete Payment (paid) or Review →
/// Get Video Instantly (`StepHeader`). [current] is 1-based.
class EinviteStepHeader extends StatelessWidget {
  const EinviteStepHeader({
    super.key,
    required this.current,
    required this.isPaid,
  });

  final int current;
  final bool isPaid;

  @override
  Widget build(BuildContext context) {
    final labels = [
      'Choose\nVideo',
      'Enter\nDetails',
      isPaid ? 'Complete\nPayment' : 'Review\nDetails',
      'Get Video\nInstantly',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              children: [
                _dot(i + 1),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: AppText.caption.copyWith(
                    color: i + 1 == current
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: i + 1 == current
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dot(int step) {
    final done = step < current;
    final active = step == current;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done || active ? AppColors.primary : AppColors.surface,
        border: Border.all(
          color: done || active ? AppColors.primary : AppColors.border,
        ),
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
          : Text(
              '$step',
              style: AppText.labelSm.copyWith(
                color: active ? Colors.white : AppColors.textSecondary,
              ),
            ),
    );
  }
}

/// "FREE", or "₹1,499 ~~₹2,999~~" (`eiv-tile-price`).
class EinvitePriceTag extends StatelessWidget {
  const EinvitePriceTag({super.key, required this.pricing, this.large = false});

  final EinvitePricing pricing;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final style = large ? AppText.price : AppText.priceSm;
    if (!pricing.isPaid) {
      return Text('FREE', style: style.copyWith(color: AppColors.successDark));
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.xs,
      children: [
        Text(einviteRupees(pricing.price), style: style),
        if (pricing.hasDiscount)
          Text(
            einviteRupees(pricing.mrp),
            style: AppText.caption.copyWith(
              decoration: TextDecoration.lineThrough,
              color: AppColors.textTertiary,
            ),
          ),
        if (large && pricing.discountPercent > 0)
          Text(
            '${pricing.discountPercent.round()}% OFF',
            style: AppText.labelSm.copyWith(color: AppColors.successDark),
          ),
      ],
    );
  }
}

/// A small coloured pill — RSVP state, "Sent", "Paused".
class EinviteStatusPill extends StatelessWidget {
  const EinviteStatusPill(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  /// `Attending` / `Not Attending` / `Pending`, and RSVP answers.
  factory EinviteStatusPill.status(String status) {
    switch (status.toLowerCase()) {
      case 'attending':
      case 'yes':
        return EinviteStatusPill(
          status == 'yes' ? 'Attending' : status,
          color: AppColors.successDark,
        );
      case 'not attending':
      case 'no':
        return EinviteStatusPill(
          status == 'no' ? 'Not attending' : status,
          color: AppColors.error,
        );
      case 'maybe':
        return const EinviteStatusPill('Maybe', color: AppColors.warning);
      default:
        return EinviteStatusPill(status, color: AppColors.textSecondary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: AppRadii.rPill,
      ),
      child: Text(label, style: AppText.caption.copyWith(color: c)),
    );
  }
}

/// Opens a link outside the app; false when nothing could handle it.
Future<bool> einviteLaunch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<void> einviteCopy(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) AppSnackbar.success(context, done);
}

/// A titled white panel (`eiv-panel`).
class EinvitePanel extends StatelessWidget {
  const EinvitePanel({super.key, required this.child, this.title});

  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) {
    // A Material, so list tiles and ink inside the panel paint correctly.
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadii.rLg,
        side: BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Text(title!, style: AppText.cardTitle),
              const SizedBox(height: AppSpacing.sm),
            ],
            child,
          ],
        ),
      ),
    );
  }
}
