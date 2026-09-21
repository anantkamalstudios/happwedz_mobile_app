/// Single place for the backend hosts every module (other than Honeymoon,
/// which has its own `HoneymoonConfig`) talks to.
///
/// Everything — main API, media, chat/AI — is served off `api.happywedz.com`;
/// AI-specific endpoints live under the `/ai` path on that same host.
library;

class ApiConfig {
  const ApiConfig._();

  static const String baseUrl = 'https://api.happywedz.com';
  static const String apiBase = 'https://api.happywedz.com';

  /// Dedicated backend subdomain used by a handful of screens (venues,
  /// home feed, vendor detail, wishlist, real-wedding stories).
  static const String backendBaseUrl = 'https://api.happywedz.com';

  /// Shaadi AI chat assistant.
  static const String aiChatBaseUrl = 'https://api.happywedz.com/ai';

  /// Movment Plus' face-matching service. Identifies the caller by an
  /// `X-User-ID` header rather than the JWT, and matching can take up to a
  /// few minutes (dlib CNN face comparison), so callers need a long timeout.
  static const String movmentPlusAiBaseUrl = 'https://api.happywedz.com/ai';

  /// SharedPreferences key the rest of the app stores the JWT under.
  static const String authTokenKey = 'auth_token';
}
