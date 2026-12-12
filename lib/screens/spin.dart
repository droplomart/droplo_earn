import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';

/// Lucky Spin — ফল সার্ভার ঠিক করে, অ্যাপ শুধু সেই ঘরে চাকা থামায়।
class SpinScreen extends StatefulWidget {
  const SpinScreen({super.key});

  @override
  State<SpinScreen> createState() => _SpinScreenState();
}

class _SpinScreenState extends State<SpinScreen> with SingleTickerProviderStateMixin {
  final DashboardStore store = DashboardStore.I;
  final math.Random _rnd = math.Random();

  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));
  Animation<double> _angle = const AlwaysStoppedAnimation<double>(0);
  double _rotation = 0; // চাকা এখন কত কোণে (রেডিয়ান)

  bool _busy = false;
  int? _spinsLeft;
  String? _error;
  bool _canRetry = false;

  /// নেটওয়ার্ক ফেইল করলে একই key আবার পাঠানো হয় —
  /// সার্ভারে আগেই স্পিন হয়ে থাকলে আগের ফলটাই আসবে, নতুন স্পিন গোনা হবে না।
  String? _pendingKey;

  static const _segColors = [
    Color(0xFF6D28D9),
    Color(0xFF0E7490),
    Color(0xFF0F766E),
    Color(0xFF1E3A8A),
  ];

  @override
  void initState() {
    super.initState();
    _spinsLeft = store.data?.spin.leftToday;
    if (store.data == null) store.refresh();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<int> get _segments => store.data?.spin.segments ?? const [];

  double _norm(double a) => a % (2 * math.pi); // Dart-এ % সবসময় ধনাত্মক ফল দেয়

  /// segment_index-এর ঘরের মাঝখান উপরের কাঁটার নিচে আনতে চাকা কতটা ঘুরবে
  Future<void> _animateTo(int index) async {
    final n = _segments.length;
    if (n == 0) return;
    final i = index.clamp(0, n - 1);
    final sweep = 2 * math.pi / n;

    // ঘরের ঠিক মাঝখানে না থেমে একটু এদিক-ওদিক — দেখতে স্বাভাবিক লাগে
    final jitter = (_rnd.nextDouble() - 0.5) * sweep * 0.6;
    final desired = _norm(-(i + 0.5) * sweep + jitter);

    final current = _rotation;
    var target = current - _norm(current) + desired + 5 * 2 * math.pi; // অন্তত ৫ পাক
    if (target - current < 4 * 2 * math.pi) target += 2 * math.pi;

    _angle = Tween<double>(begin: current, end: target)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    await _ctrl.forward(from: 0);
    _rotation = target;
  }

  Future<void> _spin() async {
    if (_busy) return;
    final left = _spinsLeft ?? store.data?.spin.leftToday ?? 0;
    if (left <= 0 && _pendingKey == null) return;

    setState(() {
      _busy = true;
      _error = null;
      _canRetry = false;
    });

    _pendingKey ??= Api.I.newRequestKey();
    try {
      final r = await Api.I.spin(_pendingKey!);
      _pendingKey = null; // সার্ভার উত্তর দিয়েছে — পরের স্পিনে নতুন key
      if (!mounted) return;
      await _animateTo(r.segmentIndex);
      if (!mounted) return;

      setState(() => _spinsLeft = r.spinsLeft);
      store.refresh(); // ব্যালেন্স আর বাকি স্পিন সবখানে আপডেট
      await _showResult(r);
    } on ApiException catch (e) {
      if (!mounted) return;
      final retryable = e.isNetwork || e.status >= 500;
      if (!retryable) _pendingKey = null;
      setState(() {
        _canRetry = retryable;
        _error = retryable ? '${e.message}\nআবার চাপলে একই স্পিনটাই পাঠানো হবে — দুইবার গোনা হবে না।' : e.message;
        if (e.code == 'spin_limit') _spinsLeft = 0;
        if (e.data['spins_left'] is int) _spinsLeft = e.data['spins_left'] as int;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _canRetry = true;
          _error = 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showResult(SpinResult r) {
    final won = r.coinsEarned > 0;
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.line),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: won ? AppColors.money : const LinearGradient(colors: [AppColors.surface2, AppColors.line]),
                ),
                child: Icon(won ? Icons.emoji_events_rounded : Icons.sentiment_neutral_rounded,
                    size: 46, color: won ? AppColors.onAccent : AppColors.muted),
              ),
              const SizedBox(height: 16),
              Text(
                won ? '+${fmtInt(r.coinsEarned)} কয়েন' : 'এবার কিছু পেলেন না',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: won ? AppColors.green : AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                r.message.isNotEmpty ? r.message : (won ? 'অভিনন্দন!' : 'পরের বার ভাগ্য ভালো হবে!'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CoinIcon(size: 18),
                  const SizedBox(width: 6),
                  Text('মোট ${fmtInt(r.coins)} কয়েন',
                      style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 18),
              AppButton(
                label: r.spinsLeft > 0 ? 'আবার ঘোরান (${r.spinsLeft} বাকি)' : 'ঠিক আছে',
                height: 48,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy, // ঘোরার সময় পেছনে যাওয়া বন্ধ
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.3),
              radius: 1.2,
              colors: [Color(0xFF22165A), AppColors.bg],
            ),
          ),
          child: SafeArea(
            child: ListenableBuilder(
              listenable: store,
              builder: (context, _) {
                final d = store.data;
                return Column(
                  children: [
                    _TopBar(busy: _busy),
                    Expanded(child: d == null ? LoadOrError(store: store) : _body(d.spin)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(SpinInfo info) {
    final segs = _segments;
    if (!info.enabled || segs.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: AppCard(child: Text('Lucky Spin এখন বন্ধ আছে। পরে আবার দেখুন।', style: TextStyle(color: AppColors.muted))),
        ),
      );
    }

    final left = _spinsLeft ?? info.leftToday;
    final canSpin = !_busy && (left > 0 || _pendingKey != null);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.purple.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: AppColors.purple.withValues(alpha: 0.5)),
            ),
            child: Text(
              left > 0 ? 'আজ বাকি $left / ${info.dailyLimit} স্পিন' : 'আজকের স্পিন শেষ — কাল আবার আসুন',
              style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(builder: (context, c) {
          final size = math.min(c.maxWidth, 340.0);
          return Center(
            child: SizedBox(
              width: size,
              height: size + 18,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 18,
                    child: AnimatedBuilder(
                      animation: _ctrl,
                      builder: (_, __) => Transform.rotate(
                        angle: _angle.value,
                        child: CustomPaint(
                          size: Size.square(size),
                          painter: _WheelPainter(segments: segs, colors: _segColors),
                        ),
                      ),
                    ),
                  ),
                  // উপরের কাঁটা
                  const Positioned(top: 0, child: CustomPaint(size: Size(34, 40), painter: _PointerPainter())),
                  // মাঝের SPIN বাটন
                  Positioned(
                    top: 18 + size / 2 - 42,
                    child: GestureDetector(
                      onTap: canSpin ? _spin : null,
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: canSpin ? AppColors.primary : const LinearGradient(colors: [AppColors.line, AppColors.surface2]),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 4),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 12)],
                        ),
                        alignment: Alignment.center,
                        child: _busy
                            ? const SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.onAccent),
                              )
                            : Text(
                                _canRetry ? 'আবার' : 'SPIN',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                  letterSpacing: 1,
                                  color: canSpin ? AppColors.onAccent : AppColors.muted,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 24),
        if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
        AppButton(
          label: _busy
              ? 'ঘুরছে...'
              : (_canRetry ? 'আবার চেষ্টা করুন' : (left > 0 ? 'চাকা ঘোরান' : 'কাল আবার আসুন')),
          icon: Icons.casino_rounded,
          loading: _busy,
          onPressed: canSpin ? _spin : null,
        ),
        const SizedBox(height: 14),
        const Text(
          'ফলাফল সার্ভারে ঠিক হয়। চাকা যেখানে থামবে সেই কয়েনই আপনার ওয়ালেটে যোগ হবে।',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.busy});
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: busy ? null : () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.text),
          ),
          const Text('Lucky Spin', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.text)),
          const Spacer(),
          ListenableBuilder(
            listenable: DashboardStore.I,
            builder: (_, __) {
              final coins = DashboardStore.I.data?.wallet.coins ?? 0;
              return Row(children: [
                const CoinIcon(size: 20),
                const SizedBox(width: 6),
                Text(fmtInt(coins), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

/// চাকা আঁকা — ঘর ০ শুরু হয় উপর থেকে, ঘড়ির কাঁটার দিকে
class _WheelPainter extends CustomPainter {
  _WheelPainter({required this.segments, required this.colors});
  final List<int> segments;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2;
    final n = segments.length;
    final sweep = 2 * math.pi / n;
    final inner = r - 12;

    // বাইরের রিং
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const LinearGradient(colors: [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309)])
            .createShader(Rect.fromCircle(center: c, radius: r)),
    );

    final rect = Rect.fromCircle(center: c, radius: inner);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..strokeWidth = 1.5;

    for (var i = 0; i < n; i++) {
      final start = -math.pi / 2 + i * sweep;
      var color = colors[i % colors.length];
      // শেষ ঘর আর প্রথম ঘর একই রঙ হলে বদলানো
      if (i == n - 1 && n > 1 && n % colors.length == 1) color = colors[1];

      canvas.drawArc(rect, start, sweep, true, Paint()..color = color);
      canvas.drawLine(c, c + Offset(math.cos(start), math.sin(start)) * inner, line);

      // লেখা — ঘরের মাঝ বরাবর
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(start + sweep / 2 + math.pi / 2);
      final coins = segments[i];
      final tp = TextPainter(
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        text: TextSpan(children: [
          TextSpan(
            text: coins == 0 ? '0' : fmtInt(coins),
            style: TextStyle(
              fontSize: n > 8 ? 16 : 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
          const TextSpan(
            text: '\nকয়েন',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xDDFFFFFF)),
          ),
        ]),
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -inner * 0.70 - tp.height / 2));
      canvas.restore();
    }

    // রিংয়ের আলো-বিন্দু
    final dot = Paint()..color = Colors.white;
    for (var k = 0; k < n * 2; k++) {
      final a = -math.pi / 2 + k * sweep / 2;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 6), 2.6, dot);
    }

    // মাঝের ছায়া
    canvas.drawCircle(c, inner * 0.30, Paint()..color = Colors.black.withValues(alpha: 0.25));
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) =>
      old.segments.length != segments.length || !_sameList(old.segments, segments);

  static bool _sameList(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// উপরের কাঁটা (নিচের দিকে মুখ)
class _PointerPainter extends CustomPainter {
  const _PointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawShadow(path, Colors.black, 4, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      Path()
        ..moveTo(5, 3)
        ..lineTo(size.width - 5, 3)
        ..lineTo(size.width / 2, size.height - 8)
        ..close(),
      Paint()..color = AppColors.red,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
