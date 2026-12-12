import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../money.dart';
import '../store.dart';
import '../theme.dart';

/// Coins -> USD. On success, Navigator.pop(true)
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

  /// On network failure the same key is resent (no double deduction). Changing the amount cancels the key.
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
    if (c == null || c <= 0) return 'Enter how many coins to convert.';
    if (c < s.minConvertCoins) return 'Convert at least ${fmtInt(s.minConvertCoins)} coins.';
    if (c > widget.wallet.coins) return 'You have ${fmtInt(widget.wallet.coins)} coins.';
    if (coinsToCents(c, s.coinsPerUsdConvert) <= 0) return 'That is too few coins to make even 1 cent.';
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
      showSnack(context, (r['message'] ?? 'Coins converted.').toString());
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final retry = e.isNetwork || e.status >= 500;
      if (!retry) _pendingKey = null;
      setState(() => _error = retry ? '${e.message}\nTap again to resend the same request — it will not be deducted twice.' : e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final c = _input;
    final cents = (c != null && c > 0) ? coinsToCents(c, s.coinsPerUsdConvert) : 0;
    final used = cents > 0 ? coinsUsedFor(cents, s.coinsPerUsdConvert) : 0;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.text,
          elevation: 0,
          title: const Text('Coins \u2192 USD', style: TextStyle(fontWeight: FontWeight.w800)),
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
                  const Text('Your coins', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Row(children: [
                    const CoinIcon(size: 30),
                    const SizedBox(width: 8),
                    Text(fmtInt(widget.wallet.coins),
                        style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.text)),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    'Rate: ${fmtInt(s.coinsPerUsdConvert)} coins = \$1.00 · Minimum ${fmtInt(s.minConvertCoins)} coins',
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
                label: 'Coins to convert',
                hint: 'At least ${fmtInt(s.minConvertCoins)}',
                icon: Icons.toll_rounded,
                suffix: TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          _coins.text = widget.wallet.coins.toString();
                          _changed();
                        },
                  child: const Text('All'),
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
                  const Text('You will get', style: TextStyle(color: AppColors.muted)),
                  const Spacer(),
                  Text(formatUsd(cents),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.green)),
                ],
              ),
            ),
            if (c != null && cents > 0 && used < c) ...[
              const SizedBox(height: 8),
              Text('${fmtInt(used)} coins will be deducted — the remaining ${fmtInt(c - used)} coins are worth less than 1 cent, so they stay in your wallet.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ],
            const SizedBox(height: 16),
            if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
            AppButton(
              label: _pendingKey != null && !_busy ? 'Try again' : 'Convert',
              icon: Icons.swap_horiz_rounded,
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            const Text(
              'Converted USD is added to your withdrawable balance right away. Conversion cannot be reversed back into coins.',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
