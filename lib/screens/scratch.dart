import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../api.dart';
import '../config.dart';
import '../store.dart';
import '../theme.dart';

/// Scratch Card sheet: 1 free/day + 1 after a rewarded video/day.
/// The prize is decided by the server when the card is claimed; the
/// scratch cover is a simple drag/tap reveal over the result.
void openScratchCard(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _ScratchSheet(),
  );
}

class _ScratchSheet extends StatefulWidget {
  const _ScratchSheet();

  @override
  State<_ScratchSheet> createState() => _ScratchSheetState();
}

class _ScratchSheetState extends State<_ScratchSheet> {
  final DashboardStore store = DashboardStore.I;
  RewardedAd? _ad;
  bool _adLoading = false;
  bool _busy = false;
  String? _pendingKey;
  bool _pendingViaAd = false;
  ScratchResult? _result;
  double _revealed = 0; // 0..1 scratch progress

  @override
  void initState() {
    super.initState();
    _loadAd();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  void _loadAd() {
    if (_ad != null || _adLoading) return;
    _adLoading = true;
    MobileAds.instance.initialize().then((_) {}, onError: (_) {});
    RewardedAd.load(
      adUnitId: AppConfig.rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          // AdMob SSV: server verifies this user really watched the video
          try {
            final uid = Api.I.userId;
            if (uid != null) {
              ad
                  .setServerSideOptions(ServerSideVerificationOptions(
                      userId: '$uid', customData: '$uid'))
                  .then((_) {}, onError: (_) {});
            }
          } catch (_) {}
          _adLoading = false;
          _ad = ad;
        },
        onAdFailedToLoad: (error) {
          _adLoading = false;
          _ad = null;
        },
      ),
    );
  }

  Future<void> _scratch({required bool viaAd}) async {
    if (_busy) return;
    if (_pendingKey == null || _pendingViaAd != viaAd) {
      _pendingKey = Api.I.newRequestKey();
      _pendingViaAd = viaAd;
    }
    setState(() => _busy = true);
    try {
      final r = await Api.I.scratchCard(viaAd: viaAd, requestKey: _pendingKey!);
      _pendingKey = null;
      await store.refresh();
      if (!mounted) return;
      setState(() {
        _result = r;
        _revealed = 0;
      });
    } on ApiException catch (e) {
      if (!e.isNetwork) _pendingKey = null;
      await store.refresh();
      if (mounted && !e.isUnauthorized) showSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) showSnack(context, 'Something went wrong. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _watchVideo() async {
    if (_busy) return;
    final ad = _ad;
    if (ad == null) {
      _loadAd();
      showSnack(context, 'No video available right now. Try again in a moment.', error: true);
      return;
    }
    _ad = null;
    setState(() => _busy = true);
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) async {
        ad.dispose();
        _loadAd();
        if (!mounted) return;
        setState(() => _busy = false);
        if (!earned) {
          showSnack(context, 'Video not completed. The card stays closed.');
          return;
        }
        await _scratch(viaAd: true);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadAd();
        if (!mounted) return;
        setState(() => _busy = false);
        showSnack(context, 'No video available right now. Try again in a moment.', error: true);
      },
    );
    await ad.show(onUserEarnedReward: (ad, reward) => earned = true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final sc = store.data?.scratch ?? ScratchInfo.disabled();
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.style_rounded, color: Colors.white, size: 38),
                ),
                const SizedBox(height: 14),
                const Text('Scratch Card',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 8),
                const Text(
                  'Scratch the card and win random coins — up to 100!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 14.5),
                ),
                const SizedBox(height: 18),
                if (_result != null) ...[
                  _ScratchReveal(
                    prizeCoins: _result!.prizeCoins,
                    coinsEarned: _result!.coinsEarned,
                    capped: _result!.capped,
                    revealed: _revealed,
                    onScratch: (v) => setState(() => _revealed = v),
                  ),
                  const SizedBox(height: 16),
                  if (_revealed >= 1)
                    AppButton(
                      label: 'Collect ${fmtInt(_result!.coinsEarned)} coins',
                      icon: Icons.check_circle_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  else
                    const Text('Drag over the card to scratch it',
                        style: TextStyle(color: AppColors.muted)),
                ] else if (!sc.enabled)
                  const Text('Scratch Card is closed right now.',
                      style: TextStyle(color: AppColors.muted))
                else if (sc.freeLeft > 0)
                  AppButton(
                    label: 'Get free card',
                    icon: Icons.style_rounded,
                    loading: _busy,
                    onPressed: () => _scratch(viaAd: false),
                  )
                else if (sc.adLeft > 0)
                  AppButton(
                    label: 'Watch video for a card',
                    icon: Icons.play_circle_rounded,
                    loading: _busy,
                    onPressed: _watchVideo,
                  )
                else
                  const Text('No cards left today. Come back tomorrow!',
                      style: TextStyle(color: AppColors.muted)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Prize under a scratch cover; dragging (or tapping) fades the cover.
class _ScratchReveal extends StatelessWidget {
  const _ScratchReveal({
    required this.prizeCoins,
    required this.coinsEarned,
    required this.capped,
    required this.revealed,
    required this.onScratch,
  });

  final int prizeCoins;
  final int coinsEarned;
  final bool capped;
  final double revealed;
  final ValueChanged<double> onScratch;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onScratch(1),
      onPanUpdate: (_) => onScratch((revealed + 0.08).clamp(0.0, 1.0)),
      child: Container(
        height: 150,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: AppColors.header,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.cyan.withValues(alpha: 0.35)),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CoinIcon(size: 36),
                const SizedBox(height: 8),
                Text('You won ${fmtInt(prizeCoins)} coins!',
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.text)),
                if (capped)
                  Text('${fmtInt(coinsEarned)} added (daily limit reached)',
                      style: const TextStyle(color: AppColors.muted)),
              ],
            ),
            if (revealed < 1)
              Positioned.fill(
                child: Opacity(
                  opacity: 1 - revealed,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)]),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: Alignment.center,
                    child: const Text('SCRATCH HERE',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
