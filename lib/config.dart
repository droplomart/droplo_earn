/// DROPLO EARN — fixed app values. No secrets here.
class AppConfig {
  AppConfig._();

  /// All API calls live under this address (trailing / included)
  static const String apiBase = 'https://earn.droplomart.com/api/';

  static const String appName = 'DROPLO EARN';
  static const String versionName = '1.0.0';

  /// Set at build time by GitHub Actions via --dart-define=BUILD_NUMBER=...
  /// Compared against the server's min_app_version.
  static const int buildNumber = int.fromEnvironment('BUILD_NUMBER', defaultValue: 1);

  /// Longest wait for any single API call
  static const Duration timeout = Duration(seconds: 20);
}
