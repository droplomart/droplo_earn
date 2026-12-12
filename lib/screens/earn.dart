import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';
import 'home.dart';

/// আয় ট্যাব — চেক-ইন, স্পিন আর টাস্কের তালিকা
class EarnScreen extends StatefulWidget {
  const EarnScreen({super.key});

  @override
  State<EarnScreen> createState() => _EarnScreenState();
}

class _EarnScreenState extends State<EarnScreen> {
  final DashboardStore store = DashboardStore.I;

  /// link টাস্কের কাউন্টডাউন দেখাতে প্রতি সেকেন্ডে আপডেট (দরকার হলেই চলে)
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    store.addListener(_syncTicker);
    _syncTicker();
  }

  @override
  void dispose() {
    store.removeListener(_syncTicker);
    _ticker?.cancel();
    super.dispose();
  }

  void _syncTicker() {
    final waiting = store.linkStarted.isNotEmpty;
    if (waiting && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!waiting && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  /// link টাস্ক শুরু — লিংক খোলে, তারপর min_seconds গোনা শুরু
  Future<void> _startLink(TaskItem t) async {
    final url = (t.url ?? '').trim();
    if (url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      var opened = false;
      if (uri != null) {
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          opened = false;
        }
      }
      if (!opened) {
        if (mounted) showSnack(context, 'লিংকটি খোলা যায়নি। পরে আবার চেষ্টা করুন।', error: true);
        return;
      }
    }
    store.markLinkStarted(t.id);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final d = store.data;
          if (d == null) return LoadOrError(store: store);
          final tasks = d.tasks.where((t) => t.type != 'checkin').toList();
          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: store.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('আয় করুন',
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.text)),
                    ),
                    _CoinChip(coins: d.wallet.coins),
                  ],
                ),
                if (d.settings.maxDailyCoins > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'আজকের আয় ${fmtInt(d.wallet.todayCoins)} / ${fmtInt(d.settings.maxDailyCoins)} কয়েন',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 14),

                const CheckinCard(),
                const SizedBox(height: 12),

                _SpinCard(spin: d.spin),
                const SizedBox(height: 12),

                const _SurveyCard(),
                const SizedBox(height: 20),

                Row(
                  children: [
                    const Text('টাস্ক',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
                    const SizedBox(width: 8),
                    Text('${tasks.where((t) => !t.completed).length}টা বাকি',
                        style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 10),

                if (tasks.isEmpty)
                  const AppCard(
                    child: Text('এখন কোনো টাস্ক নেই। একটু পরে আবার দেখুন।', style: TextStyle(color: AppColors.muted)),
                  )
                else
                  for (final t in tasks) ...[
                    _TaskCard(task: t, action: _action(t)),
                    const SizedBox(height: 10),
                  ],

                const SizedBox(height: 6),
                const Text(
                  'লিংক টাস্ক: "শুরু করুন" চাপলে লিংক খুলবে। কাজটা শেষ করে অ্যাপে ফিরে এসে সময় শেষ হলে ক্লেইম করুন।',
                  style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// প্রতিটা টাস্কের ডান পাশের বাটন/ব্যাজ
  Widget _action(TaskItem t) {
    if (t.completed) {
      return const _Badge(text: 'সম্পন্ন ✓', color: AppColors.green);
    }
    if (!t.claimable) {
      return const _Badge(text: 'শীঘ্রই আসছে', color: AppColors.amber);
    }

    final busy = store.claiming.contains(t.id);
    final left = store.secondsLeft(t); // null = এখনো শুরু হয়নি
    if (left == null) {
      return _SmallButton(label: 'শুরু করুন', onPressed: () => _startLink(t));
    }
    if (left > 0) {
      return _Badge(text: 'অপেক্ষা ${left}s', color: AppColors.cyan);
    }
    return _SmallButton(
      label: 'ক্লেইম +${fmtInt(t.rewardCoins)}',
      loading: busy,
      onPressed: () => store.claim(context, t),
    );
  }
}

class _CoinChip extends StatelessWidget {
  const _CoinChip({required this.coins});
  final int coins;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CoinIcon(size: 20),
          const SizedBox(width: 6),
          Text(fmtInt(coins), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
        ],
      ),
    );
  }
}

class _SpinCard extends StatelessWidget {
  const _SpinCard({required this.spin});
  final SpinInfo spin;

  @override
  Widget build(BuildContext context) {
    final can = spin.enabled && spin.leftToday > 0;
    return AppCard(
      gradient: const LinearGradient(
        colors: [Color(0xFF2A1B5E), Color(0xFF14204A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      onTap: () => openSpin(context),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF7C3AED), AppColors.purple]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.casino_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Spin to Win',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 2),
                Text(
                  !spin.enabled
                      ? 'Lucky Spin এখন বন্ধ'
                      : (can ? 'আজ ${spin.leftToday}টা স্পিন বাকি' : 'আজকের স্পিন শেষ — কাল আবার'),
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: can ? AppColors.purple : AppColors.muted, size: 30),
        ],
      ),
    );
  }
}

/// TheoremReach survey offerwall কার্ড
class _SurveyCard extends StatefulWidget {
  const _SurveyCard();

  @override
  State<_SurveyCard> createState() => _SurveyCardState();
}

class _SurveyCardState extends State<_SurveyCard> {
  bool _loading = false;

  Future<void> _open() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final url = await Api.I.offerwallLink('theoremreach');
      final uri = Uri.tryParse(url);
      var opened = false;
      if (uri != null) {
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          opened = false;
        }
      }
      if (!opened && mounted) {
        showSnack(context, 'সার্ভে পেজ খোলা যায়নি। পরে আবার চেষ্টা করুন।', error: true);
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } catch (_) {
      if (mounted) showSnack(context, 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      gradient: const LinearGradient(
        colors: [Color(0xFF0B3B4D), Color(0xFF14204A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      onTap: _open,
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: AppColors.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.poll_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Survey করে আয় করুন',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
                SizedBox(height: 2),
                Text('ছোট সার্ভে শেষ করলেই কয়েন ওয়ালেটে যোগ হবে',
                    style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
          ),
          _loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.cyan),
                )
              : const Icon(Icons.chevron_right_rounded, color: AppColors.cyan, size: 30),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.action});
  final TaskItem task;
  final Widget action;

  IconData get _typeIcon {
    switch (task.type) {
      case 'link':
        return Icons.link_rounded;
      case 'video':
        return Icons.smart_display_rounded;
      case 'youtube':
        return Icons.ondemand_video_rounded;
      case 'app_install':
        return Icons.install_mobile_rounded;
      default:
        return Icons.task_alt_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = task;
    final emoji = (t.icon != null && t.icon!.trim().isNotEmpty && !t.icon!.startsWith('http')) ? t.icon!.trim() : null;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Opacity(
        opacity: t.completed ? 0.65 : 1,
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: emoji != null
                  ? Text(emoji, style: const TextStyle(fontSize: 22))
                  : Icon(_typeIcon, color: AppColors.cyan, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.text, fontSize: 15)),
                  if (t.description != null && t.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(t.description!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const CoinIcon(size: 16),
                      const SizedBox(width: 4),
                      Text(fmtInt(t.rewardCoins),
                          style: const TextStyle(color: AppColors.amber, fontWeight: FontWeight.w800, fontSize: 13)),
                      const SizedBox(width: 8),
                      _Badge(
                        text: t.repeatType == 'daily' ? 'প্রতিদিন' : 'একবার',
                        color: AppColors.muted,
                        small: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            action,
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color, this.small = false});
  final String text;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 10, vertical: small ? 2 : 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(text,
          style: TextStyle(color: color, fontSize: small ? 11 : 12.5, fontWeight: FontWeight.w700)),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onPressed, this.loading = false});
  final String label;
  final VoidCallback onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 92),
      child: SizedBox(
        height: 38,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.primary, borderRadius: BorderRadius.circular(12)),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: loading ? null : onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.onAccent),
                        )
                      : Text(label,
                          style: const TextStyle(
                              color: AppColors.onAccent, fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
