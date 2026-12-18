import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with a valid anchor rect.
///
/// iOS (notably iPad) throws `sharePositionOrigin: argument must be set` when
/// the share sheet has no non-zero source rect. The rect comes from
/// [context]'s render box, falling back to the centre of the screen.
Future<ShareResult> shareSafely(BuildContext context, ShareParams params) {
  Rect? origin;
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize && box.attached) {
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (!rect.isEmpty) origin = rect;
  }
  if (origin == null) {
    final size = MediaQueryData.fromView(View.of(context)).size;
    origin = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: 1,
      height: 1,
    );
  }
  return SharePlus.instance.share(
    ShareParams(
      text: params.text,
      subject: params.subject,
      title: params.title,
      files: params.files,
      sharePositionOrigin: origin,
    ),
  );
}
