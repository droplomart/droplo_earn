/// DROPLO EARN — অ্যাপের স্থির মান। এখানে কোনো গোপন তথ্য নেই।
class AppConfig {
  AppConfig._();

  /// সব API এই ঠিকানার নিচে (শেষে / আছে)
  static const String apiBase = 'https://earn.droplomart.com/api/';

  static const String appName = 'DROPLO EARN';
  static const String versionName = '1.0.0';

  /// GitHub Actions বিল্ডের সময় --dart-define=BUILD_NUMBER=... দিয়ে বসায়।
  /// সার্ভারের min_app_version এর সাথে তুলনা হবে।
  static const int buildNumber = int.fromEnvironment('BUILD_NUMBER', defaultValue: 1);

  /// প্রতিটা API কলের সর্বোচ্চ অপেক্ষা
  static const Duration timeout = Duration(seconds: 20);
}
