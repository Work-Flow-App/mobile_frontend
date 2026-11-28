/* flutter run --dart-define-from-file=env/.env.dev
 */
class Env {
  static const String baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'https://api.dev2.workfloow.app/api/v1',
  );

  static const String someApiKey = String.fromEnvironment(
    'SOME_API_KEY',
    defaultValue: '',
  );

  static const String googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );
  
  /// Override with --dart-define=NOTIFICATION_WS_URL=https://host/ws-notifications
  /// when your gateway exposes SockJS at another public path.
  static String get notificationSocketUrl {
    const override = String.fromEnvironment('NOTIFICATION_WS_URL');
    if (override.isNotEmpty) return override;
    final uri = Uri.parse(baseUrl);
    final rootPath = uri.path.endsWith('/api/v1')
        ? uri.path.substring(0, uri.path.length - '/api/v1'.length)
        : uri.path.replaceFirst(RegExp(r'/$'), '');
    return uri.replace(path: '$rootPath/ws-notifications', query: null, fragment: null).toString();
  }
}
