import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../api.dart';
import '../config.dart';
import '../money.dart';
import '../push.dart';
import '../store.dart';
import '../theme.dart';
import 'leaderboard.dart';
import 'notifications.dart';
import 'quiz.dart';
import 'scratch.dart';
import 'spin.dart';

/// Home tab — every number comes from the server dashboard
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenTab});

  /// Switch to another tab (2 = Wallet, 3 = Invite)
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    final store = DashboardStore.I;
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final d = store.data;
          if (d == null) return LoadOrError(store: store);

          final s = d.settings;
          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: store.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _Greeting(name: d.user.name),
                const SizedBox(height: 14),

                if (store.error != null) ...[
                  _InfoStrip(text: 'Could not load the latest data: ${store.error}', color: AppColors.red),
                  const SizedBox(height: 10),
                ],
                if (s.needsUpdate) ...[
                  const _InfoStrip(
                    text: 'A new version of the app is available. Please update to get everything.',
                    color: AppColors.amber,
                    icon: Icons.system_update_rounded,
                  ),
                  const SizedBox(height: 10),
                ],
                if (s.notice.trim().isNotEmpty) ...[
                  _InfoStrip(text: s.notice.trim(), color: AppColors.cyan, icon: Icons.campaign_rounded),
                  const SizedBox(height: 10),
                ],

                BalanceCard(wallet: d.wallet, settings: s),
                const SizedBox(height: 14),

                _OfferBanner(referralBonus: s.referralBonus, onTap: () => onOpenTab(3)),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.casino_rounded,
                        title: 'Lucky Spin',
                        subtitle: d.spin.enabled ? '${d.spin.leftToday}/${d.spin.dailyLimit} left today' : 'Closed now',
                        gradient: const LinearGradient(colors: [Color(0xFF7C3AED), AppColors.purple]),
                        onTap: () => openSpin(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.card_giftcard_rounded,
                        title: 'Mystery Box',
                        subtitle: !d.mystery.enabled
                            ? 'Closed now'
                            : d.mystery.freeLeft > 0
                                ? 'Free box ready'
                                : d.mystery.adLeft > 0
                                    ? 'Watch video'
                                    : 'Come back tomorrow',
                        gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFF97316)]),
                        onTap: () => openMysteryBox(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.redeem_rounded,
                        title: 'Free Bonus',
                        subtitle: !d.bonus.enabled
                            ? 'Closed now'
                            : d.bonus.available
                                ? 'Claim ${fmtInt(d.bonus.coins)} coins'
                                : d.bonus.claimsLeft > 0
                                    ? 'Next ${bonusWaitText(d.bonus.nextAvailableAt)}'
                                    : 'Come back tomorrow',
                        gradient: AppColors.primary,
                        onTap: () => openFreeBonus(context),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.style_rounded,
                        title: 'Scratch Card',
                        subtitle: !d.scratch.enabled
                            ? 'Closed now'
                            : d.scratch.freeLeft > 0
                                ? 'Free card ready'
                                : d.scratch.adLeft > 0
                                    ? 'Watch video'
                                    : 'Come back tomorrow',
                        gradient: const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)]),
                        onTap: () => openScratchCard(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.quiz_rounded,
                        title: 'Daily Quiz',
                        subtitle: !d.quiz.enabled
                            ? 'Closed now'
                            : d.quiz.done
                                ? 'Done: +${fmtInt(d.quiz.coinsEarned)} coins'
                                : 'Win up to ${fmtInt(d.quiz.maxCoins)} coins',
                        gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)]),
                        onTap: () => openQuiz(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.emoji_events_rounded,
                        title: 'Leaderboard',
                        subtitle: s.leaderboardEnabled ? 'Weekly contest' : 'Closed now',
                        gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFD97706)]),
                        onTap: () => openLeaderboard(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const CheckinCard(),
                const SizedBox(height: 18),

                Row(
                  children: [
                    const Text('Recent transactions',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
                    const Spacer(),
                    TextButton(onPressed: () => onOpenTab(2), child: const Text('See all')),
                  ],
                ),
                if (d.recent.isEmpty)
                  const AppCard(
                    child: Text('No transactions yet. Do a task to earn your first coins!',
                        style: TextStyle(color: AppColors.muted)),
                  )
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < d.recent.length && i < 5; i++) ...[
                          if (i > 0) const Divider(height: 1, color: AppColors.line),
                          TxnTile(txn: d.recent[i]),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Open the Quiz screen; refresh data on return
void openQuiz(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const QuizScreen()))
      .then((_) => DashboardStore.I.refresh());
}

/// Open the Leaderboard screen
void openLeaderboard(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
}

/// Open the Spin screen; refresh data on return
void openSpin(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const SpinScreen()))
      .then((_) => DashboardStore.I.refresh());
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.primary),
          alignment: Alignment.center,
          child: Text(
            name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.onAccent),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Welcome 👋', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.text)),
            ],
          ),
        ),
        const _NotificationBell(),
      ],
    );
  }
}

/// Bell with unread badge; opens the notification inbox.
class _NotificationBell extends StatefulWidget {
  const _NotificationBell();

  @override
  State<_NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<_NotificationBell> {
  @override
  void initState() {
    super.initState();
    Push.I.refreshUnread();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Push.I.unread,
      builder: (context, unread, _) {
        return IconButton(
          tooltip: 'Notifications',
          onPressed: () {
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))
                .then((_) => Push.I.refreshUnread());
          },
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            backgroundColor: AppColors.red,
            child: const Icon(Icons.notifications_outlined, color: AppColors.text, size: 26),
          ),
        );
      },
    );
  }
}

class _InfoStrip extends StatelessWidget {
  const _InfoStrip({required this.text, required this.color, this.icon = Icons.info_outline_rounded});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.text, height: 1.4))),
        ],
      ),
    );
  }
}

/// Big coin balance card
class BalanceCard extends StatelessWidget {
  const BalanceCard({super.key, required this.wallet, required this.settings});
  final Wallet wallet;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final max = settings.maxDailyCoins;
    final today = wallet.todayCoins;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.header,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.35)),
        boxShadow: [BoxShadow(color: AppColors.cyan.withValues(alpha: 0.12), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Total coins', style: TextStyle(color: AppColors.muted)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.teal.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('Today +${fmtInt(today)}',
                    style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const CoinIcon(size: 34),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(fmtInt(wallet.coins),
                      style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: AppColors.text)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 18, color: AppColors.green),
              const SizedBox(width: 6),
              Text('Cash: ${formatUsdString(wallet.cashAvailable)}',
                  style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 15)),
              if (wallet.cashHeld != '0.00') ...[
                const SizedBox(width: 8),
                Text('(pending ${formatUsdString(wallet.cashHeld)})', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ],
          ),
          if (max > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (today / max).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: AppColors.line,
                color: today >= max ? AppColors.amber : AppColors.cyan,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              today >= max
                  ? "Today's limit reached (${fmtInt(max)} coins) — come back tomorrow"
                  : "Today's earnings ${fmtInt(today)} / ${fmtInt(max)} coins",
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfferBanner extends StatelessWidget {
  const _OfferBanner({required this.referralBonus, required this.onTap});
  final int referralBonus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      gradient: AppColors.banner,
      padding: const EdgeInsets.all(18),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Invite your friends',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(height: 4),
                Text(
                  referralBonus > 0
                      ? 'Earn ${fmtInt(referralBonus)} coins for every successful referral'
                      : 'Share your referral code',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
            child: const Icon(Icons.group_add_rounded, color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}

/// Small home tiles (Spin / Mystery Box / Free Bonus)
class FeatureTile extends StatelessWidget {
  const FeatureTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
    this.soon = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Gradient gradient;
  final VoidCallback onTap;
  final bool soon;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
      onTap: onTap,
      child: Opacity(
        opacity: soon ? 0.6 : 1,
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 8),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.text)),
            const SizedBox(height: 2),
            Text(subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: soon ? AppColors.amber : AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

/// Daily check-in card — on both Home and Earn tabs
class CheckinCard extends StatelessWidget {
  const CheckinCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = DashboardStore.I;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final t = store.checkinTask;
        if (t == null) return const SizedBox.shrink();
        final busy = store.claiming.contains(t.id);
        return AppCard(
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: t.completed ? AppColors.money : AppColors.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(t.completed ? Icons.event_available_rounded : Icons.calendar_month_rounded,
                    color: AppColors.onAccent, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Daily check-in',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
                    const SizedBox(height: 2),
                    Text(
                      t.completed
                          ? "Today's check-in is done. Come back tomorrow!"
                          : 'Check in today to get ${fmtInt(t.rewardCoins)} coins',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (t.completed)
                const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 34)
              else
                SizedBox(
                  width: 96,
                  child: AppButton(
                    label: '+${fmtInt(t.rewardCoins)}',
                    height: 42,
                    loading: busy,
                    onPressed: () => store.claim(context, t),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One transaction row (Home and Wallet)
class TxnTile extends StatelessWidget {
  const TxnTile({super.key, required this.txn});
  final Txn txn;

  IconData get _icon {
    switch (txn.source) {
      case 'checkin':
        return Icons.calendar_month_rounded;
      case 'spin':
        return Icons.casino_rounded;
      case 'referral':
        return Icons.group_add_rounded;
      case 'signup':
        return Icons.celebration_rounded;
      case 'convert':
        return Icons.swap_horiz_rounded;
      case 'withdraw_hold':
      case 'withdraw_release':
      case 'withdraw_paid':
        return Icons.account_balance_wallet_rounded;
      case 'mystery':
        return Icons.card_giftcard_rounded;
      case 'bonus':
        return Icons.redeem_rounded;
      case 'scratch':
        return Icons.style_rounded;
      case 'quiz':
        return Icons.quiz_rounded;
      case 'admin_adjust':
        return Icons.admin_panel_settings_rounded;
      default:
        return Icons.task_alt_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = txn;
    final String amountText;
    final Color amountColor;
    if (t.isPayoutInfo) {
      amountText = 'Sent ✓';
      amountColor = AppColors.green;
    } else {
      final sign = t.isCredit ? '+' : '−';
      amountText = t.isCoin ? '$sign${t.amount} coins' : '$sign${formatUsdString(t.amount)}';
      amountColor = t.isCredit ? (t.isCoin ? AppColors.cyan : AppColors.green) : AppColors.red;
    }
    final title = (t.note != null && t.note!.trim().isNotEmpty) ? t.note!.trim() : sourceLabel(t.source);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(12)),
            child: Icon(_icon, size: 20, color: AppColors.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(fmtDate(t.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(amountText, style: TextStyle(color: amountColor, fontWeight: FontWeight.w800, fontSize: 13.5)),
        ],
      ),
    );
  }
}

// =====================================================================
// Mystery Box + Free Bonus
// =====================================================================

/// "in 2h 15m" / "in 45m" / "soon" for the next free bonus.
String bonusWaitText(DateTime? next) {
  if (next == null) return 'tomorrow';
  final diff = next.difference(DateTime.now());
  if (diff.isNegative) return 'soon';
  final h = diff.inHours;
  final m = diff.inMinutes % 60;
  if (h > 0) return 'in ${h}h ${m}m';
  if (m > 0) return 'in ${m}m';
  return 'soon';
}

void openMysteryBox(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _MysteryBoxSheet(),
  );
}

void openFreeBonus(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _FreeBonusSheet(),
  );
}

class _SheetShell extends StatelessWidget {
  const _SheetShell({required this.icon, required this.gradient, required this.title, required this.children});

  final IconData icon;
  final Gradient gradient;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(20)),
              child: Icon(icon, color: Colors.white, size: 38),
            ),
            const SizedBox(height: 14),
            Text(title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _MysteryBoxSheet extends StatefulWidget {
  const _MysteryBoxSheet();

  @override
  State<_MysteryBoxSheet> createState() => _MysteryBoxSheetState();
}

class _MysteryBoxSheetState extends State<_MysteryBoxSheet> {
  final DashboardStore store = DashboardStore.I;
  RewardedAd? _ad;
  bool _adLoading = false;
  bool _busy = false;
  String? _pendingKey;
  bool _pendingViaAd = false;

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

  Future<void> _open({required bool viaAd}) async {
    if (_busy) return;
    // Same key on retry after a network failure: no second box counts.
    if (_pendingKey == null || _pendingViaAd != viaAd) {
      _pendingKey = Api.I.newRequestKey();
      _pendingViaAd = viaAd;
    }
    setState(() => _busy = true);
    try {
      final r = await Api.I.mysteryBox(viaAd: viaAd, requestKey: _pendingKey!);
      _pendingKey = null;
      await store.refresh();
      if (!mounted) return;
      Navigator.of(context).pop();
      _showPrize(r);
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

  void _showPrize(MysteryResult r) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Mystery Box opened!',
            style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800)),
        content: Text(
          r.capped
              ? 'You won ${fmtInt(r.prizeCoins)} coins. ${fmtInt(r.coinsEarned)} added (daily limit reached).'
              : 'You won ${fmtInt(r.coinsEarned)} coins!',
          style: const TextStyle(color: AppColors.muted, fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Collect', style: TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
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
          showSnack(context, 'Video not completed. The box stays closed.');
          return;
        }
        await _open(viaAd: true);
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
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final m = store.data?.mystery ?? MysteryInfo.disabled();
        return _SheetShell(
          icon: Icons.card_giftcard_rounded,
          gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFF97316)]),
          title: 'Mystery Box',
          children: [
            const Text(
              'Open the box and win random coins — up to 500!',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 14.5),
            ),
            const SizedBox(height: 18),
            if (!m.enabled)
              const Text('Mystery Box is closed right now.',
                  style: TextStyle(color: AppColors.muted))
            else if (m.freeLeft > 0)
              AppButton(
                label: 'Open free box',
                icon: Icons.lock_open_rounded,
                loading: _busy,
                onPressed: () => _open(viaAd: false),
              )
            else if (m.adLeft > 0)
              AppButton(
                label: 'Watch video for another box',
                icon: Icons.play_circle_rounded,
                loading: _busy,
                onPressed: _watchVideo,
              )
            else
              const Text('No boxes left today. Come back tomorrow!',
                  style: TextStyle(color: AppColors.muted)),
          ],
        );
      },
    );
  }
}

class _FreeBonusSheet extends StatefulWidget {
  const _FreeBonusSheet();

  @override
  State<_FreeBonusSheet> createState() => _FreeBonusSheetState();
}

class _FreeBonusSheetState extends State<_FreeBonusSheet> {
  final DashboardStore store = DashboardStore.I;
  bool _busy = false;
  String? _pendingKey;

  Future<void> _claim() async {
    if (_busy) return;
    _pendingKey ??= Api.I.newRequestKey();
    setState(() => _busy = true);
    try {
      final r = await Api.I.freeBonus(_pendingKey!);
      _pendingKey = null;
      await store.refresh();
      if (!mounted) return;
      Navigator.of(context).pop();
      showSnack(context, 'Free Bonus claimed: +${fmtInt(r.coinsEarned)} coins');
    } on ApiException catch (e) {
      // 429 bonus_wait / bonus_limit / daily_limit: show server message.
      if (!e.isNetwork) _pendingKey = null;
      await store.refresh();
      if (mounted && !e.isUnauthorized) showSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) showSnack(context, 'Something went wrong. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final b = store.data?.bonus ?? BonusInfo.disabled();
        return _SheetShell(
          icon: Icons.redeem_rounded,
          gradient: AppColors.primary,
          title: 'Free Bonus',
          children: [
            Text(
              'Claim ${fmtInt(b.coins)} free coins every ${b.intervalHours} hours.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 14.5),
            ),
            const SizedBox(height: 18),
            if (!b.enabled)
              const Text('Free Bonus is closed right now.',
                  style: TextStyle(color: AppColors.muted))
            else if (b.available)
              AppButton(
                label: 'Claim ${fmtInt(b.coins)} coins',
                icon: Icons.redeem_rounded,
                loading: _busy,
                onPressed: _claim,
              )
            else if (b.claimsLeft > 0)
              Text('Next bonus ${bonusWaitText(b.nextAvailableAt)}. ${b.claimsLeft} left today.',
                  style: const TextStyle(color: AppColors.muted))
            else
              const Text('You claimed all bonuses for today. Come back tomorrow!',
                  style: TextStyle(color: AppColors.muted)),
          ],
        );
      },
    );
  }
}
