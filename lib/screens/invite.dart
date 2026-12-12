import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import '../theme.dart';

/// Invite tab — referral code, copy, bonuses, stats
class InviteScreen extends StatelessWidget {
  const InviteScreen({super.key});

  Future<void> _copy(BuildContext context, String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showSnack(context, done);
  }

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
          final code = d.user.referCode;
          final shareText = StringBuffer()
            ..writeln('Join ${s.appName} — earn coins with small tasks and withdraw to PayPal, Binance or Bitcoin!')
            ..writeln()
            ..write('Use my referral code when you register: $code');
          if (s.referredBonus > 0) {
            shareText
              ..writeln()
              ..write('Join with the code and earn ${fmtInt(s.referralUnlockCoins)} coins to get a ${fmtInt(s.referredBonus)} coin bonus.');
          }

          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: store.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const Text('Invite your friends',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.text)),
                const SizedBox(height: 14),

                // Code card
                AppCard(
                  gradient: AppColors.banner,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text('Your referral code', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.35), style: BorderStyle.solid),
                        ),
                        child: SelectableText(
                          code,
                          style: const TextStyle(
                              fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _WhiteButton(
                              icon: Icons.copy_rounded,
                              label: 'Copy code',
                              onTap: () => _copy(context, code, 'Referral code copied'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _WhiteButton(
                              icon: Icons.forward_to_inbox_rounded,
                              label: 'Copy message',
                              onTap: () => _copy(context, shareText.toString(),
                                  'Message copied — paste it into WhatsApp/Messenger to send'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Bonuses for both sides
                Row(
                  children: [
                    Expanded(
                      child: _BonusBox(
                        title: 'You get',
                        coins: s.referralBonus,
                        note: 'when your friend earns ${fmtInt(s.referralUnlockCoins)} coins',
                        color: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _BonusBox(
                        title: 'Your friend gets',
                        coins: s.referredBonus,
                        note: 'after earning ${fmtInt(s.referralUnlockCoins)} coins',
                        color: AppColors.purple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Stats
                AppCard(
                  child: Row(
                    children: [
                      Expanded(child: _stat('Total referrals', fmtInt(d.referralCount), AppColors.text)),
                      Container(width: 1, height: 40, color: AppColors.line),
                      Expanded(child: _stat('Earned from referrals', '${fmtInt(d.referralCoins)} coins', AppColors.amber)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                const Text('How it works',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 10),
                const _Step(n: '1', title: 'Share your code', text: 'Copy the message above and send it to a friend.'),
                const _Step(n: '2', title: 'Your friend registers', text: 'They enter your code in the "Referral code" field when signing up.'),
                _Step(
                  n: '3',
                  title: 'Your friend earns',
                  text: 'Once your friend earns ${fmtInt(s.referralUnlockCoins)} coins in total from tasks, check-ins or spins, the condition is met.',
                ),
                _Step(
                  n: '4',
                  title: 'You both get a bonus',
                  text: 'As soon as the condition is met, coins are added to both wallets'
                      '${s.referralBonus > 0 ? ' (you ${fmtInt(s.referralBonus)}, your friend ${fmtInt(s.referredBonus)})' : ''}.',
                ),
                if (d.referralPending > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${fmtInt(d.referralPending)} friend(s) are on their way to meeting the condition — you will get the bonus once they do.',
                    style: const TextStyle(color: AppColors.amber, fontSize: 13, height: 1.5),
                  ),
                ],
                if (d.myReferralPending) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Your own referral bonus is pending: you have earned ${fmtInt(d.myReferralEarned)}/${fmtInt(s.referralUnlockCoins)} coins.',
                    style: const TextStyle(color: AppColors.cyan, fontSize: 13, height: 1.5),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'No referral bonus is paid for your own extra accounts or accounts opened on the same phone.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => Column(
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 18)),
        ],
      );
}

class _WhiteButton extends StatelessWidget {
  const _WhiteButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: const Color(0xFF4C1D95)),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(color: Color(0xFF4C1D95), fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BonusBox extends StatelessWidget {
  const _BonusBox({required this.title, required this.coins, required this.note, required this.color});
  final String title;
  final int coins;
  final String note;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 6),
          Row(children: [
            const CoinIcon(size: 20),
            const SizedBox(width: 6),
            Text(coins > 0 ? fmtInt(coins) : '—',
                style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 22)),
          ]),
          const SizedBox(height: 4),
          Text(note, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.text});
  final String n;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.primary),
              alignment: Alignment.center,
              child: Text(n, style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.onAccent)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
