/// A catalogue tile — port of the website's `EinviteTemplateTile.jsx`.
///
/// Draws the design's first page from its own data (the web does the same
/// for every card whose thumbnail is missing or from the old editor), with
/// a "▶ 0:10" badge on videos, "N cards" on sets, the set's event names, and
/// the price on videos (they are the only priced designs).
library;

import 'package:flutter/material.dart';

import '../../../core/core.dart';
import '../../data/einvite_design.dart';
import '../../data/einvite_share_models.dart';
import '../einvite_page_view.dart';
import '../einvite_widgets.dart';

class EinviteTemplateTile extends StatelessWidget {
  const EinviteTemplateTile({super.key, required this.card, this.onTap});

  final Map<String, dynamic> card;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pages = getCardPages(card);
    final isVideo = isVideoCard(card);
    final thumbnail = '${card['thumbnailUrl'] ?? ''}';
    final version = num.tryParse('${card['designVersion'] ?? ''}') ?? 0;
    final useThumbnail = thumbnail.isNotEmpty && version >= 2;
    final summary = !isVideo && pages.length > 1
        ? einviteCardSetSummary(pages)
        : '';
    final name = '${card['name'] ?? ''}';

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: AppRadii.rMd,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: AppColors.blush,
                    child: useThumbnail
                        ? NetworkImageWidget(url: thumbnail, fit: BoxFit.cover)
                        : pages.isEmpty
                        ? const SizedBox.shrink()
                        : Center(
                            child: IgnorePointer(
                              child: EinvitePageView(page: pages.first),
                            ),
                          ),
                  ),
                  if (isVideo || pages.length > 1)
                    Positioned(
                      left: AppSpacing.sm,
                      top: AppSpacing.sm,
                      child: AppBadge(
                        compact: true,
                        background: Colors.black.withValues(alpha: 0.6),
                        label: isVideo
                            ? '▶ ${einviteDuration(einviteVideoSeconds(card))}'
                            : '${pages.length} cards',
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.labelSm,
          ),
          if (summary.isNotEmpty)
            Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption,
            ),
          if (isVideo) EinvitePriceTag(pricing: EinvitePricing.of(card)),
        ],
      ),
    );
  }
}
