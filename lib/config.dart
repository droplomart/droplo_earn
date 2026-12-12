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

  /// AdMob (public IDs, not secrets)
  static const String admobAppId = 'ca-app-pub-8921538551293595~4738658377';
  static const String admobRewardedUnitId = 'ca-app-pub-8921538551293595/5809690750';

  /// Google test rewarded unit. Keep false for release: the owner device
  /// is a registered AdMob test device, so it sees test ads on the real unit.
  static const String admobTestRewardedUnitId = 'ca-app-pub-3940256099942544/5224354917';
  static const bool useTestAds = false;

  static String get rewardedAdUnitId => useTestAds ? admobTestRewardedUnitId : admobRewardedUnitId;

  /// Longest wait for any single API call
  static const Duration timeout = Duration(seconds: 20);
}
