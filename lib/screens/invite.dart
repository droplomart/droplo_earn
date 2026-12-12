import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import '../theme.dart';

/// ইনভাইট ট্যাব — রেফার কোড, কপি, বোনাস, পরিসংখ্যান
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
            ..writeln('${s.appName}-এ যোগ দিন — ছোট টাস্ক করে কয়েন আয় করুন, bKash/Nagad-এ টাকা তুলুন!')
            ..writeln()
            ..write('রেজিস্ট্রেশনের সময় আমার রেফার কোড দিন: $code');
          if (s.referredBonus > 0) {
            shareText
              ..writeln()
              ..write('কোড দিয়ে জয়েন করে ${fmtInt(s.referralUnlockCoins)} কয়েন আয় করলে আপনি পাবেন ${fmtInt(s.referredBonus)} কয়েন বোনাস।');
          }

          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: store.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const Text('বন্ধুদের ইনভাইট করুন',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.text)),
                const SizedBox(height: 14),

                // কোড কার্ড
                AppCard(
                  gradient: AppColors.banner,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text('আপনার রেফার কোড', style: TextStyle(color: Colors.white70)),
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
                              label: 'কোড কপি',
                              onTap: () => _copy(context, code, 'রেফার কোড কপি হয়েছে'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _WhiteButton(
                              icon: Icons.forward_to_inbox_rounded,
                              label: 'বার্তা কপি',
                              onTap: () => _copy(context, shareText.toString(),
                                  'বার্তা কপি হয়েছে — WhatsApp/Messenger-এ পেস্ট করে পাঠান'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // বোনাস দুই দিক
                Row(
                  children: [
                    Expanded(
                      child: _BonusBox(
                        title: 'আপনি পাবেন',
                        coins: s.referralBonus,
                        note: 'বন্ধু ${fmtInt(s.referralUnlockCoins)} কয়েন আয় করলে',
                        color: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _BonusBox(
                        title: 'বন্ধু পাবে',
                        coins: s.referredBonus,
                        note: '${fmtInt(s.referralUnlockCoins)} কয়েন আয় করলে',
                        color: AppColors.purple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // পরিসংখ্যান
                AppCard(
                  child: Row(
                    children: [
                      Expanded(child: _stat('মোট রেফারেল', '${fmtInt(d.referralCount)} জন', AppColors.text)),
                      Container(width: 1, height: 40, color: AppColors.line),
                      Expanded(child: _stat('রেফারেল থেকে আয়', '${fmtInt(d.referralCoins)} কয়েন', AppColors.amber)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                const Text('কীভাবে কাজ করে',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 10),
                const _Step(n: '১', title: 'কোড শেয়ার করুন', text: 'উপরের বার্তাটা কপি করে বন্ধুকে পাঠান।'),
                const _Step(n: '২', title: 'বন্ধু একাউন্ট খুলবে', text: 'রেজিস্ট্রেশনের সময় "রেফার কোড" ঘরে আপনার কোড দেবে।'),
                _Step(
                  n: '৩',
                  title: 'বন্ধু কাজ করবে',
                  text: 'বন্ধু টাস্ক/চেক-ইন/স্পিন করে মোট ${fmtInt(s.referralUnlockCoins)} কয়েন আয় করলেই শর্ত পূরণ হবে।',
                ),
                _Step(
                  n: '৪',
                  title: 'দুজনেই বোনাস',
                  text: 'শর্ত পূরণের সাথে সাথে আপনার আর বন্ধুর ওয়ালেটে কয়েন যোগ হবে'
                      '${s.referralBonus > 0 ? ' (আপনি ${fmtInt(s.referralBonus)}, বন্ধু ${fmtInt(s.referredBonus)})' : ''}।',
                ),
                if (d.referralPending > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${fmtInt(d.referralPending)} জন বন্ধু শর্ত পূরণের পথে আছে — পূরণ হলেই বোনাস পাবেন।',
                    style: const TextStyle(color: AppColors.amber, fontSize: 13, height: 1.5),
                  ),
                ],
                if (d.myReferralPending) ...[
                  const SizedBox(height: 8),
                  Text(
                    'আপনার নিজের রেফারেল বোনাস বাকি: ${fmtInt(d.myReferralEarned)}/${fmtInt(s.referralUnlockCoins)} কয়েন আয় হয়েছে।',
                    style: const TextStyle(color: AppColors.cyan, fontSize: 13, height: 1.5),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'নিজের অন্য একাউন্ট বা একই ফোনে খোলা একাউন্টে রেফার বোনাস দেওয়া হয় না।',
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
