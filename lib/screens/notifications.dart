import 'package:flutter/material.dart';

import '../api.dart';
import '../push.dart';
import '../theme.dart';

/// Notification inbox: broadcasts + own alerts, newest first.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<NotificationItem>? _items;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await Api.I.notifications();
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _loading = false;
      });
      Push.I.unread.value = page.unread;
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _markAll() async {
    try {
      await Api.I.markAllNotificationsRead();
      Push.I.unread.value = 0;
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _tap(NotificationItem item) async {
    if (item.isRead) return;
    setState(() {
      _items = [
        for (final i in _items ?? const <NotificationItem>[])
          i.id == item.id ? i.copyWith(isRead: true) : i,
      ];
    });
    try {
      final unread = await Api.I.markNotificationRead(item.id);
      Push.I.unread.value = unread;
    } catch (_) {
      // Read state will resync on next load.
    }
  }

  IconData _icon(String type) {
    switch (type) {
      case 'survey':
        return Icons.poll_rounded;
      case 'reminder':
        return Icons.alarm_rounded;
      case 'leaderboard':
        return Icons.emoji_events_rounded;
      case 'withdrawal':
        return Icons.account_balance_wallet_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  String _when(String createdAt) {
    final dt = DateTime.tryParse(createdAt.replaceFirst(' ', 'T'));
    if (dt == null) return createdAt;
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: AppColors.bg,
        actions: [
          if (items != null && items.any((i) => !i.isRead))
            TextButton(onPressed: _markAll, child: const Text('Mark all read')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.cyan))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.muted)),
                        const SizedBox(height: 14),
                        AppButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _load),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.cyan,
                  backgroundColor: AppColors.surface,
                  onRefresh: _load,
                  child: items == null || items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 160),
                            Icon(Icons.notifications_none_rounded, size: 56, color: AppColors.muted),
                            SizedBox(height: 12),
                            Text('No notifications yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.muted, fontSize: 15)),
                            SizedBox(height: 6),
                            Text('High-coin surveys and updates will appear here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.muted)),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final item = items[i];
                            return InkWell(
                              onTap: () => _tap(item),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: item.isRead ? AppColors.surface : AppColors.surface2,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: item.isRead ? AppColors.line : AppColors.cyan.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: AppColors.primary,
                                      ),
                                      child: Icon(_icon(item.type), color: AppColors.onAccent, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(item.title,
                                                    style: TextStyle(
                                                      fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w800,
                                                      color: AppColors.text,
                                                    )),
                                              ),
                                              if (!item.isRead)
                                                Container(
                                                  width: 9,
                                                  height: 9,
                                                  decoration: const BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: AppColors.cyan,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(item.body,
                                              style: const TextStyle(color: AppColors.muted, height: 1.4)),
                                          const SizedBox(height: 5),
                                          Text(_when(item.createdAt),
                                              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
