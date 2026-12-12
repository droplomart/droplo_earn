import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../config.dart';
import '../store.dart';
import '../theme.dart';

/// প্রোফাইল ট্যাব — শুধু যা সত্যিই কাজ করে
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _openUrl(BuildContext context, String url, String what) async {
    final u = url.trim();
    if (u.isEmpty) {
      showSnack(context, '$what শীঘ্রই আসছে।');
      return;
    }
    final uri = Uri.tryParse(u);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && context.mounted) showSnack(context, 'লিংকটি খোলা যায়নি।', error: true);
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.line)),
        title: const Text('লগআউট করবেন?', style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800)),
        content: const Text('আপনার কয়েন আর টাকা একাউন্টে নিরাপদ থাকবে। আবার লগইন করলেই সব দেখতে পাবেন।',
            style: TextStyle(color: AppColors.muted, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('না')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('লগআউট', style: TextStyle(color: AppColors.red, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (yes == true) {
      await Api.I.logout(); // লগইন স্ক্রিনে যাওয়া main.dart নিজেই করবে
    }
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
          final u = d.user;
          final s = d.settings;

          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: store.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const Text('প্রোফাইল', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.text)),
                const SizedBox(height: 14),

                AppCard(
                  gradient: AppColors.header,
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.primary),
                        alignment: Alignment.center,
                        child: Text(
                          u.name.isNotEmpty ? u.name.characters.first.toUpperCase() : '?',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.onAccent),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
                            const SizedBox(height: 2),
                            Text(u.phone, style: const TextStyle(color: AppColors.muted, letterSpacing: 0.5)),
                            if ((u.email ?? '').isNotEmpty)
                              Text(u.email!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text('সদস্য নম্বর #${u.id}', style: const TextStyle(color: AppColors.teal, fontSize: 12.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(
                    children: [
                      _Tile(
                        icon: Icons.card_giftcard_rounded,
                        title: 'রেফার কোড',
                        trailing: Text(u.referCode,
                            style: const TextStyle(
                                color: AppColors.cyan, fontWeight: FontWeight.w900, letterSpacing: 2)),
                        onTap: () async {
                          await Clipboard.setData(ClipboardData(text: u.referCode));
                          if (context.mounted) showSnack(context, 'রেফার কোড কপি হয়েছে');
                        },
                      ),
                      const Divider(height: 1, color: AppColors.line),
                      _Tile(
                        icon: Icons.toll_rounded,
                        title: 'কয়েন',
                        trailing: Text(fmtInt(d.wallet.coins),
                            style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w800)),
                      ),
                      const Divider(height: 1, color: AppColors.line),
                      _Tile(
                        icon: Icons.group_rounded,
                        title: 'মোট রেফারেল',
                        trailing: Text('${fmtInt(d.referralCount)} জন',
                            style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                  child: Text('সাহায্য ও তথ্য', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(
                    children: [
                      _Tile(
                        icon: Icons.support_agent_rounded,
                        title: 'সাপোর্ট (Telegram)',
                        subtitle: s.supportTelegram.isEmpty ? 'শীঘ্রই আসছে' : 'সমস্যা হলে আমাদের লিখুন',
                        onTap: () => _openUrl(context, s.supportTelegram, 'সাপোর্ট'),
                      ),
                      const Divider(height: 1, color: AppColors.line),
                      _Tile(
                        icon: Icons.privacy_tip_rounded,
                        title: 'প্রাইভেসি পলিসি',
                        subtitle: s.privacyUrl.isEmpty ? 'শীঘ্রই আসছে' : null,
                        onTap: () => _openUrl(context, s.privacyUrl, 'প্রাইভেসি পলিসি'),
                      ),
                      const Divider(height: 1, color: AppColors.line),
                      _Tile(
                        icon: Icons.info_outline_rounded,
                        title: 'অ্যাপ ভার্সন',
                        trailing: Text('${AppConfig.versionName} (${AppConfig.buildNumber})',
                            style: const TextStyle(color: AppColors.muted)),
                      ),
                      if (s.needsUpdate) ...[
                        const Divider(height: 1, color: AppColors.line),
                        const _Tile(
                          icon: Icons.system_update_rounded,
                          title: 'নতুন ভার্সন এসেছে',
                          subtitle: 'সাপোর্ট থেকে নতুন APK নিন',
                          iconColor: AppColors.amber,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: const BorderSide(color: AppColors.red),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _confirmLogout(context),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('লগআউট', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor = AppColors.cyan,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600)),
                  if (subtitle != null)
                    Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (trailing == null && onTap != null)
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
