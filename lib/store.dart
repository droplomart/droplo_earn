import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

/// Home, Earn আর Spin — তিনটা স্ক্রিনই একই dashboard তথ্য দেখায়।
/// তাই তথ্য এক জায়গায় রাখা হয়: একবার লোড, সবাই দেখে, একটা বদলালে সবখানে আপডেট।
class DashboardStore extends ChangeNotifier {
  DashboardStore._();
  static final DashboardStore I = DashboardStore._();

  Dashboard? data;
  bool loading = false;
  String? error;
  DateTime? _loadedAt;
  Future<void>? _inflight;

  /// কোন টাস্ক এখন ক্লেইম হচ্ছে (ডাবল-ট্যাপ আটকাতে)
  final Set<int> claiming = <int>{};

  /// link টাস্ক কখন খোলা হয়েছিল (min_seconds গোনার জন্য)
  final Map<int, DateTime> linkStarted = <int, DateTime>{};

  TaskItem? get checkinTask {
    final d = data;
    if (d == null) return null;
    for (final t in d.tasks) {
      if (t.type == 'checkin') return t;
    }
    return null;
  }

  /// একসাথে কয়েকবার ডাকলেও সার্ভারে একটাই রিকোয়েস্ট যাবে
  Future<void> refresh() {
    return _inflight ??= _load().whenComplete(() => _inflight = null);
  }

  /// ট্যাবে ফিরলে — শেষ লোড পুরোনো হলে তবেই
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
      error = 'তথ্য লোড করা যায়নি। আবার চেষ্টা করুন।';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// লগআউটের সময় সব মুছে ফেলা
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

  /// link টাস্কে ক্লেইমের আগে আর কত সেকেন্ড বাকি (না খোলা হলে null)
  int? secondsLeft(TaskItem t) {
    final start = linkStarted[t.id];
    if (start == null) return null;
    final left = t.minSeconds - DateTime.now().difference(start).inSeconds;
    return left > 0 ? left : 0;
  }

  /// টাস্ক ক্লেইম — সার্ভারের বাংলা বার্তা দেখায়, তারপর তথ্য রিফ্রেশ
  Future<void> claim(BuildContext context, TaskItem task) async {
    if (claiming.contains(task.id)) return;
    claiming.add(task.id);
    notifyListeners();
    try {
      final r = await Api.I.claimTask(task.id);
      linkStarted.remove(task.id);
      if (context.mounted) {
        showSnack(context, (r['message'] ?? 'কয়েন যোগ হয়েছে').toString());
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
// ছোট সাহায্যকারী (কয়েকটা স্ক্রিনে লাগে)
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
      return 'সাইনআপ বোনাস';
    case 'task':
      return 'টাস্ক';
    case 'checkin':
      return 'ডেইলি চেক-ইন';
    case 'referral':
      return 'রেফারেল বোনাস';
    case 'spin':
      return 'Lucky Spin';
    case 'convert':
      return 'কয়েন → টাকা';
    case 'withdraw_hold':
      return 'উইথড্র অনুরোধ';
    case 'withdraw_release':
      return 'উইথড্র বাতিল — টাকা ফেরত';
    case 'withdraw_paid':
      return 'উইথড্র পাঠানো হয়েছে';
    case 'admin_adjust':
      return 'অ্যাডমিন সংশোধন';
    case 'offerwall':
      return 'অফার';
    default:
      return source;
  }
}

/// প্রথমবার লোড না হলে: ঘুরন্ত চিহ্ন বা এরর + আবার চেষ্টা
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
              child: AppButton(label: 'আবার চেষ্টা', icon: Icons.refresh_rounded, onPressed: store.refresh),
            ),
          ],
        ),
      ),
    );
  }
}
