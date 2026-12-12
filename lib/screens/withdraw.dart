import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../money.dart';
import '../theme.dart';

/// উইথড্র — সফল হলে Navigator.pop(true)
class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key, required this.wallet, required this.settings});
  final Wallet wallet;
  final AppSettings settings;

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  final _amount = TextEditingController();
  final _account = TextEditingController();
  String? _method;
  bool _busy = false;
  String? _error;

  /// নেটওয়ার্ক ফেইল হলে একই key আবার যায় — সার্ভারে আগেই জমা হয়ে থাকলে
  /// নতুন উইথড্র হবে না, আগেরটাই ফেরত আসবে। কোনো ঘর বদলালে key বাতিল।
  String? _pendingKey;

  static const _methods = {
    'bkash': (name: 'bKash', color: Color(0xFFE2136E)),
    'nagad': (name: 'Nagad', color: Color(0xFFF7941D)),
    'rocket': (name: 'Rocket', color: Color(0xFF8C3494)),
  };

  List<String> get _enabled =>
      widget.settings.withdrawMethods.where((m) => _methods.containsKey(m)).toList();

  @override
  void initState() {
    super.initState();
    final list = _enabled;
    if (list.length == 1) _method = list.first;
  }

  @override
  void dispose() {
    _amount.dispose();
    _account.dispose();
    super.dispose();
  }

  /// কোনো ঘর বদলালে আগের অসম্পূর্ণ অনুরোধের key আর ব্যবহার হবে না
  void _inputChanged() {
    if (!_busy && _pendingKey != null) _pendingKey = null;
    setState(() {});
  }

  int get _availableP => parsePaisa(widget.wallet.cashAvailable) ?? 0;

  /// ফোনে আগে থেকে ধরা ভুল (সার্ভার আবারও যাচাই করে)
  String? _validate() {
    final s = widget.settings;
    final a = parsePaisa(_amount.text);
    if (a == null || a <= 0) return 'সঠিক টাকার পরিমাণ দিন (যেমন 150 বা 150.50)।';
    if (s.minWithdraw > 0 && a < s.minWithdraw * 100) return 'সর্বনিম্ন উইথড্র ৳${s.minWithdraw}।';
    if (s.maxWithdraw > 0 && a > s.maxWithdraw * 100) return 'সর্বোচ্চ উইথড্র ৳${s.maxWithdraw}।';
    if (a > _availableP) return 'আপনার ব্যালেন্স ৳${widget.wallet.cashAvailable} — এর বেশি তোলা যাবে না।';
    if (_method == null) return 'পেমেন্ট মেথড বেছে নিন।';
    final acc = _account.text.trim();
    final ok = _method == 'rocket'
        ? RegExp(r'^01[3-9]\d{8}\d?$').hasMatch(acc)
        : RegExp(r'^01[3-9]\d{8}$').hasMatch(acc);
    if (!ok) {
      return _method == 'rocket'
          ? 'সঠিক Rocket নম্বর দিন (১১ বা ১২ ডিজিট)।'
          : 'সঠিক ${_methods[_method]!.name} নম্বর দিন (01XXXXXXXXX)।';
    }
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
      final r = await Api.I.withdraw(
        amount: _amount.text.trim(),
        method: _method!,
        accountNumber: _account.text.trim(),
        requestKey: _pendingKey!,
      );
      _pendingKey = null;
      if (!mounted) return;
      final wd = r['withdrawal'] is Map ? Map<String, dynamic>.from(r['withdrawal'] as Map) : <String, dynamic>{};
      await _showSuccess((r['message'] ?? 'উইথড্র অনুরোধ জমা হয়েছে।').toString(), wd);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final retry = e.isNetwork || e.status >= 500;
      if (!retry) _pendingKey = null;
      setState(() => _error = retry ? '${e.message}\nআবার চাপলে একই অনুরোধ পাঠানো হবে — দুইবার কাটা হবে না।' : e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showSuccess(String message, Map<String, dynamic> wd) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24), side: const BorderSide(color: AppColors.line)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.money),
                child: const Icon(Icons.check_rounded, size: 48, color: AppColors.onAccent),
              ),
              const SizedBox(height: 16),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
              const SizedBox(height: 10),
              if (wd.isNotEmpty)
                Text(
                  'পরিমাণ ৳${wd['amount']} · পাবেন ৳${wd['net_amount']}\n${_methods[wd['method']]?.name ?? wd['method']} · ${wd['account_number']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
              const SizedBox(height: 6),
              const Text('অবস্থা ওয়ালেটের "উইথড্র অনুরোধ" অংশে দেখতে পাবেন।',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
              const SizedBox(height: 18),
              AppButton.money(label: 'ঠিক আছে', height: 48, onPressed: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final methods = _enabled;
    final a = parsePaisa(_amount.text);
    final bp = percentToBp(s.withdrawFeePercent);
    final fee = (a != null && bp > 0) ? feePaisa(a, bp) : 0;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.text,
          elevation: 0,
          title: const Text('উইথড্র', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            // বড় ব্যালেন্স
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF0F3D2E), Color(0xFF0E1838)]),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.green.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('তোলা যাবে', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('৳${widget.wallet.cashAvailable}',
                        style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: AppColors.green)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'সর্বনিম্ন ৳${s.minWithdraw} · সর্বোচ্চ ৳${s.maxWithdraw}'
                    '${bp > 0 ? ' · ফি ${s.withdrawFeePercent}%' : ' · কোনো ফি নেই'}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            const Text('কোথায় নেবেন', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 10),
            if (methods.isEmpty)
              const AppCard(child: Text('এখন কোনো পেমেন্ট মেথড চালু নেই।', style: TextStyle(color: AppColors.muted)))
            else
              Row(
                children: [
                  for (var i = 0; i < methods.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _methodCard(methods[i])),
                  ],
                ],
              ),
            const SizedBox(height: 18),
            TextField(
              controller: _account,
              keyboardType: TextInputType.phone,
              enabled: !_busy,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(_method == 'rocket' ? 12 : 11),
              ],
              onChanged: (_) => _inputChanged(),
              style: const TextStyle(color: AppColors.text, letterSpacing: 1.2),
              decoration: appInput(
                label: _method == null ? 'অ্যাকাউন্ট নম্বর' : '${_methods[_method]!.name} নম্বর',
                hint: _method == 'rocket' ? '01XXXXXXXXX বা ১২ ডিজিট' : '01XXXXXXXXX',
                icon: Icons.phone_android_rounded,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              enabled: !_busy,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(12)],
              onChanged: (_) => _inputChanged(),
              style: const TextStyle(color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w700),
              decoration: appInput(
                label: 'টাকার পরিমাণ',
                hint: s.minWithdraw > 0 ? 'কমপক্ষে ${s.minWithdraw}' : null,
                icon: Icons.payments_rounded,
                suffix: TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final maxP = s.maxWithdraw > 0 ? s.maxWithdraw * 100 : _availableP;
                          final v = _availableP < maxP ? _availableP : maxP;
                          _amount.text = paisaToStr(v).replaceAll(',', '');
                          _inputChanged();
                        },
                  child: const Text('সব'),
                ),
              ),
            ),
            if (a != null && a > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  children: [
                    _row('উইথড্র', '৳${paisaToStr(a)}'),
                    if (fee > 0) _row('ফি (${s.withdrawFeePercent}%)', '− ৳${paisaToStr(fee)}'),
                    const Divider(color: AppColors.line),
                    _row('আপনি পাবেন', '৳${paisaToStr(a - fee > 0 ? a - fee : 0)}', strong: true),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
            AppButton.money(
              label: _pendingKey != null && !_busy ? 'আবার চেষ্টা করুন' : 'উইথড্র করুন',
              icon: Icons.send_rounded,
              loading: _busy,
              onPressed: methods.isEmpty ? null : _submit,
            ),
            const SizedBox(height: 12),
            const Text(
              'অনুরোধ জমা হলে টাকা "প্রক্রিয়াধীন" থাকবে। যাচাই শেষে আপনার নম্বরে পাঠানো হবে। ভুল নম্বর দিলে টাকা ফেরত আনা কঠিন — নম্বর দুইবার মিলিয়ে নিন।',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _methodCard(String m) {
    final info = _methods[m]!;
    final on = _method == m;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _busy
          ? null
          : () {
              _method = m;
              _inputChanged();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: on ? info.color.withValues(alpha: 0.18) : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? info.color : AppColors.line, width: on ? 2 : 1),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: info.color, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(info.name[0],
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            ),
            const SizedBox(height: 6),
            Text(info.name, style: TextStyle(fontWeight: FontWeight.w800, color: on ? AppColors.text : AppColors.muted)),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Text(label, style: TextStyle(color: strong ? AppColors.text : AppColors.muted)),
            const Spacer(),
            Text(value,
                style: TextStyle(
                  color: strong ? AppColors.green : AppColors.text,
                  fontWeight: strong ? FontWeight.w900 : FontWeight.w600,
                  fontSize: strong ? 16 : 14,
                )),
          ],
        ),
      );
}
