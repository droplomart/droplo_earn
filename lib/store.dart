import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

/// Home, Earn and Spin all show the same dashboard data.
/// So it lives in one place: loaded once, seen by all, updated everywhere.
class DashboardStore extends ChangeNotifier {
  DashboardStore._();
  static final DashboardStore I = DashboardStore._();

  Dashboard? data;
  bool loading = false;
  String? error;
  DateTime? _loadedAt;
  Future<void>? _inflight;

  /// Which tasks are being claimed right now (prevents double-taps)
  final Set<int> claiming = <int>{};

  /// When a link task was opened (to count min_seconds)
  final Map<int, DateTime> linkStarted = <int, DateTime>{};

  TaskItem? get checkinTask {
    final d = data;
    if (d == null) return null;
    for (final t in d.tasks) {
      if (t.type == 'checkin') return t;
    }
    return null;
  }

  /// Even if called several times at once, only one request goes to the server
  Future<void> refresh() {
    return _inflight ??= _load().whenComplete(() => _inflight = null);
  }

  /// When returning to a tab — only if the last load is stale
  void refreshIfStale([Duration maxAge = const Duration(seconds: 15)]) {
    final t = _loadedAt;
    if (t == null || DateTime.now().difference(t) > maxAge) refresh();
  }

  Future<void> _load() async {
    loading = true;
    notifyListeners();
    try {
      data = await Api.I.dashboard();
      error = null;
      _loadedAt = DateTime.now();
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not load your data. Please try again.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Clear everything on logout
  void clear() {
    data = null;
    error = null;
    _loadedAt = null;
    claiming.clear();
    linkStarted.clear();
    notifyListeners();
  }

  void markLinkStarted(int taskId) {
    linkStarted[taskId] = DateTime.now();
    notifyListeners();
  }

  /// Seconds left before a link task can be claimed (null if not opened)
  int? secondsLeft(TaskItem t) {
    final start = linkStarted[t.id];
    if (start == null) return null;
    final left = t.minSeconds - DateTime.now().difference(start).inSeconds;
    return left > 0 ? left : 0;
  }

  /// Claim a task — shows the server message, then refreshes data
  Future<void> claim(BuildContext context, TaskItem task) async {
    if (claiming.contains(task.id)) return;
    claiming.add(task.id);
    notifyListeners();
    try {
      final r = await Api.I.claimTask(task.id);
      linkStarted.remove(task.id);
      if (context.mounted) {
        showSnack(context, (r['message'] ?? 'Coins added').toString());
      }
    } on ApiException catch (e) {
      if (e.code == 'already_claimed') linkStarted.remove(task.id);
      if (context.mounted && !e.isUnauthorized) showSnack(context, e.message, error: true);
    } finally {
      claiming.remove(task.id);
      notifyListeners();
    }
    await refresh();
  }
}

// =====================================================================
// Small helpers (used by several screens)
// =====================================================================

/// 12345 → "12,345"
String fmtInt(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// "2026-12-12 15:40:00" → "12/12, 03:40 PM"
String fmtDate(String raw) {
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  String two(int v) => v.toString().padLeft(2, '0');
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${two(d.day)}/${two(d.month)}, ${two(h)}:${two(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String sourceLabel(String source) {
  switch (source) {
    case 'signup':
      return 'Signup bonus';
    case 'task':
      return 'Task';
    case 'checkin':
      return 'Daily check-in';
    case 'referral':
      return 'Referral bonus';
    case 'spin':
      return 'Lucky Spin';
    case 'convert':
      return 'Coins \u2192 USD';
    case 'withdraw_hold':
      return 'Withdrawal request';
    case 'withdraw_release':
      return 'Withdrawal cancelled — refunded';
    case 'withdraw_paid':
      return 'Withdrawal sent';
    case 'admin_adjust':
      return 'Admin adjustment';
    case 'offerwall':
      return 'Offer';
    case 'mystery':
      return 'Mystery Box';
    case 'bonus':
      return 'Free Bonus';
    case 'scratch':
      return 'Scratch Card';
    case 'quiz':
      return 'Daily Quiz';
    default:
      return source;
  }
}

/// If the first load has not finished: spinner, or error + retry
class LoadOrError extends StatelessWidget {
  const LoadOrError({super.key, required this.store});
  final DashboardStore store;

  @override
  Widget build(BuildContext context) {
    if (store.error == null || store.loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.cyan));
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ErrorBox(store.error!),
            const SizedBox(height: 16),
            SizedBox(
              width: 200,
              child: AppButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: store.refresh),
            ),
          ],
        ),
      ),
    );
  }
}
