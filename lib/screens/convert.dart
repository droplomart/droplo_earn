import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../money.dart';
import '../store.dart';
import '../theme.dart';

/// কয়েন → টাকা। সফল হলে Navigator.pop(true)
class ConvertScreen extends StatefulWidget {
  const ConvertScreen({super.key, required this.wallet, required this.settings});
  final Wallet wallet;
  final AppSettings settings;

  @override
  State<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends State<ConvertScreen> {
  final _coins = TextEditingController();
  bool _busy = false;
  String? _error;

  /// নেটওয়ার্ক ফেইলে একই key আবার যায় (দুইবার কাটা হবে না)। সংখ্যা বদলালে key বাতিল।
  String? _pendingKey;

  @override
  void dispose() {
    _coins.dispose();
    super.dispose();
  }

  int? get _input {
    final t = _coins.text.trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  void _changed() {
    if (!_busy && _pendingKey != null) _pendingKey = null;
    setState(() {});
  }

  String? _validate() {
    final s = widget.settings;
    final c = _input;
    if (c == null || c <= 0) return 'কত কয়েন বদলাবেন লিখুন।';
    if (c < s.minConvertCoins) return 'কমপক্ষে ${fmtInt(s.minConvertCoins)} কয়েন বদলাতে হবে।';
    if (c > widget.wallet.coins) return 'আপনার আছে ${fmtInt(widget.wallet.coins)} কয়েন।';
    if (coinsToPaisa(c, s.coinsPerTaka) <= 0) return 'এত কম কয়েনে ১ পয়সাও হয় না।';
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    _pendingKey ??= Api.I.newRequestKey();

    try {
      final r = await Api.I.convert(coins: _input!, requestKey: _pendingKey!);
      _pendingKey = null;
      if (!mounted) return;
      showSnack(context, (r['message'] ?? 'কয়েন বদলানো হয়েছে।').toString());
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final retry = e.isNetwork || e.status >= 500;
      if (!retry) _pendingKey = null;
      setState(() => _error = retry ? '${e.message}\nআবার চাপলে একই অনুরোধ যাবে — দুইবার কাটা হবে না।' : e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final c = _input;
    final paisa = (c != null && c > 0) ? coinsToPaisa(c, s.coinsPerTaka) : 0;
    final used = paisa > 0 ? coinsUsedFor(paisa, s.coinsPerTaka) : 0;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.text,
          elevation: 0,
          title: const Text('কয়েন → টাকা', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            AppCard(
              gradient: AppColors.header,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('আপনার কয়েন', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Row(children: [
                    const CoinIcon(size: 30),
                    const SizedBox(width: 8),
                    Text(fmtInt(widget.wallet.coins),
                        style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.text)),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    'রেট: ${fmtInt(s.coinsPerTaka)} কয়েন = ৳১ · সর্বনিম্ন ${fmtInt(s.minConvertCoins)} কয়েন',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _coins,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
              onChanged: (_) => _changed(),
              style: const TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700),
              decoration: appInput(
                label: 'কত কয়েন বদলাবেন',
                hint: 'কমপক্ষে ${s.minConvertCoins}',
                icon: Icons.toll_rounded,
                suffix: TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          _coins.text = widget.wallet.coins.toString();
                          _changed();
                        },
                  child: const Text('সব'),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.arrow_downward_rounded, color: AppColors.green),
                  const SizedBox(width: 10),
                  const Text('আপনি পাবেন', style: TextStyle(color: AppColors.muted)),
                  const Spacer(),
                  Text('৳${paisaToStr(paisa)}',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.green)),
                ],
              ),
            ),
            if (c != null && paisa > 0 && used < c) ...[
              const SizedBox(height: 8),
              Text('কাটা হবে ${fmtInt(used)} কয়েন — বাকি ${fmtInt(c - used)} কয়েন ১ পয়সার কম, তাই ওয়ালেটেই থাকবে।',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ],
            const SizedBox(height: 16),
            if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
            AppButton(
              label: _pendingKey != null && !_busy ? 'আবার চেষ্টা করুন' : 'বদলান',
              icon: Icons.swap_horiz_rounded,
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            const Text(
              'বদলানো টাকা সাথে সাথে "তোলা যাবে" ব্যালেন্সে যোগ হবে। একবার বদলালে আবার কয়েনে ফেরানো যায় না।',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
