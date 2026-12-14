/// HappyWedz design system.
///
/// One import gives a screen the whole toolkit:
/// ```dart
/// import 'package:happy_wedz/core/core.dart';
/// ```
///
/// Nothing in here touches networking, models or business logic — it is
/// presentation only, so existing API/auth code keeps working untouched.
library;

export 'theme/app_colors.dart';
export 'theme/app_motion.dart';
export 'theme/app_scroll_behavior.dart';
export 'theme/app_spacing.dart';
export 'theme/app_theme.dart';
export 'theme/app_typography.dart';

export 'widgets/animated_page.dart';
export 'widgets/app_card.dart';
export 'widgets/app_feedback.dart';
export 'widgets/app_scaffold.dart';
export 'widgets/app_snackbar.dart';
export 'widgets/app_text_field.dart';
export 'widgets/brand_splash.dart';
export 'widgets/empty_state.dart';
export 'widgets/error_state.dart';
export 'widgets/home_button.dart';
export 'widgets/loading_shimmer.dart';
export 'widgets/network_image_widget.dart';
export 'widgets/premium_button.dart';
export 'widgets/pressable.dart';
export 'widgets/section_header.dart';
export 'widgets/unfocus_on_push.dart';
