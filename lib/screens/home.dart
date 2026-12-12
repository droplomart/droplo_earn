import 'package:flutter/material.dart';

import '../api.dart';
import '../money.dart';
import '../store.dart';
import '../theme.dart';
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
                        subtitle: 'Coming soon',
                        gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFF97316)]),
                        soon: true,
                        onTap: () => showSnack(context, 'Mystery Box is coming soon!'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FeatureTile(
                        icon: Icons.redeem_rounded,
                        title: 'Free Bonus',
                        subtitle: 'Coming soon',
                        gradient: AppColors.primary,
                        soon: true,
                        onTap: () => showSnack(context, 'Free Bonus is coming soon!'),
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
      ],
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
