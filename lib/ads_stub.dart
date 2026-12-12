// Temporary diagnostic stub replacing google_mobile_ads to isolate launch crash.
class MobileAds {
  static final MobileAds instance = MobileAds._();
  MobileAds._();
  Future<void> initialize() async {}
}
class AdRequest { const AdRequest(); }
class LoadAdError {}
class RewardItem {}
class RewardedAdLoadCallback {
  RewardedAdLoadCallback({required this.onAdLoaded, required this.onAdFailedToLoad});
  final void Function(RewardedAd) onAdLoaded;
  final void Function(LoadAdError) onAdFailedToLoad;
}
class FullScreenContentCallback {
  FullScreenContentCallback({this.onAdDismissedFullScreenContent, this.onAdFailedToShowFullScreenContent});
  final void Function(RewardedAd)? onAdDismissedFullScreenContent;
  final void Function(RewardedAd, Object)? onAdFailedToShowFullScreenContent;
}
class RewardedAd {
  FullScreenContentCallback? fullScreenContentCallback;
  static void load({required String adUnitId, required AdRequest request, required RewardedAdLoadCallback rewardedAdLoadCallback}) {
    rewardedAdLoadCallback.onAdFailedToLoad(LoadAdError());
  }
  Future<void> show({required void Function(RewardedAd, RewardItem) onUserEarnedReward}) async {}
  void dispose() {}
}
