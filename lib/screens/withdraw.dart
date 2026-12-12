import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../money.dart';
import '../theme.dart';

/// Withdraw (USD) — on success, Navigator.pop(true)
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

  /// On network failure the same key is resent — if the request already
  /// reached the server, the old one comes back instead of a new withdrawal.
  /// Changing any field cancels the key.
  String? _pendingKey;

  static const _methods = {
    'paypal': (name: 'PayPal', color: Color(0xFF0070BA)),
    'binance': (name: 'Binance (USDT)', color: Color(0xFFF0B90B)),
    'bitcoin': (name: 'Bitcoin', color: Color(0xFFF7931A)),
  };

  /// Fallback minimums (whole USD) if the server config has none for a method.
  static const _defaultMins = {'paypal': 20, 'binance': 5, 'bitcoin': 50};

  /// Server-enabled methods we know how to render, de-duplicated, in server order.
  List<String> get _enabled {
    final seen = <String>{};
    return widget.settings.withdrawMethods
        .where((m) => _methods.containsKey(m) && seen.add(m))
        .toList();
  }

  /// Minimum for a method in whole USD (server config wins over defaults).
  int _minFor(String method) =>
      widget.settings.withdrawMethodMins[method] ?? _defaultMins[method] ?? 0;

  @override
  void initState() {
    super.initState();
    final list = _enabled;
    if (list.isNotEmpty) _method = list.first;
  }

  @override
  void dispose() {
    _amount.dispose();
    _account.dispose();
    super.dispose();
  }

  /// Changing any field invalidates the previous unfinished request's key
  void _inputChanged() {
    if (!_busy && _pendingKey != null) _pendingKey = null;
    setState(() {});
  }

  int get _availableC => parseUsdCents(widget.wallet.cashAvailable) ?? 0;

  /// Client-side account checks, mirroring the server rules.
  static bool _validAccount(String method, String acc) {
    switch (method) {
      case 'paypal':
        return RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$').hasMatch(acc);
      case 'binance':
        // Binance UID (6-15 digits) or a USDT wallet address (20-64 alphanumeric)
        return RegExp(r'^(\d{6,15}|[A-Za-z0-9]{20,64})$').hasMatch(acc);
      case 'bitcoin':
        // bech32 (bc1..., any case) or legacy base58 (1.../3...)
        return RegExp(r'^([Bb][Cc]1[a-zA-Z0-9]{25,62}|[13][a-km-zA-HJ-NP-Z1-9]{25,39})$')
            .hasMatch(acc);
      default:
        return false;
    }
  }

  String get _accountLabel {
    switch (_method) {
      case 'paypal':
        return 'PayPal email';
      case 'binance':
        return 'Binance UID or USDT address';
      case 'bitcoin':
        return 'Bitcoin address';
      default:
        return 'Account';
    }
  }

  String get _accountHint {
    switch (_method) {
      case 'paypal':
        return 'you@example.com';
      case 'binance':
        return 'e.g. 123456789';
      case 'bitcoin':
        return 'bc1...';
      default:
        return '';
    }
  }

  IconData get _accountIcon {
    switch (_method) {
      case 'paypal':
        return Icons.email_rounded;
      case 'bitcoin':
        return Icons.currency_bitcoin;
      default:
        return Icons.account_balance_wallet_rounded;
    }
  }

  /// Mistakes caught on the phone first (the server checks again).
  String? _validate() {
    final s = widget.settings;
    final a = parseUsdCents(_amount.text);
    if (a == null || a <= 0) return 'Enter a valid amount in USD (e.g. 20 or 20.50).';
    if (_method == null) return 'Choose a payment method.';
    final min = _minFor(_method!);
    if (min > 0 && a < min * 100) {
      return 'Minimum withdrawal via ${_methods[_method]!.name} is ${formatUsd(min * 100)}.';
    }
    if (s.maxWithdraw > 0 && a > s.maxWithdraw * 100) {
      return 'Maximum withdrawal is ${formatUsd(s.maxWithdraw * 100)}.';
    }
    if (a > _availableC) {
      return 'Your balance is ${formatUsdString(widget.wallet.cashAvailable)} — you cannot withdraw more than that.';
    }
    final acc = _account.text.trim();
    if (!_validAccount(_method!, acc)) {
      switch (_method) {
        case 'paypal':
          return 'Enter a valid PayPal email address.';
        case 'binance':
          return 'Enter a valid Binance UID (6-15 digits) or USDT address.';
        case 'bitcoin':
          return 'Enter a valid Bitcoin address.';
        default:
          return 'Enter a valid account.';
      }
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
      await _showSuccess((r['message'] ?? 'Withdrawal request submitted.').toString(), wd);
      if (mounted) Navigator.of(context).pop(true);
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
                  'Amount ${formatUsdString('${wd['amount']}')} · You get ${formatUsdString('${wd['net_amount']}')}\n${_methods[wd['method']]?.name ?? wd['method']} · ${wd['account_number']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
              const SizedBox(height: 6),
              const Text('You can track the status under "Withdrawal requests" in your wallet.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
              const SizedBox(height: 18),
              AppButton.money(label: 'OK', height: 48, onPressed: () => Navigator.of(ctx).pop()),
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
    final a = parseUsdCents(_amount.text);
    final bp = percentToBp(s.withdrawFeePercent);
    final fee = (a != null && bp > 0) ? feeCents(a, bp) : 0;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.text,
          elevation: 0,
          title: const Text('Withdraw', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            // Big balance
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
                  const Text('Available to withdraw', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(formatUsdString(widget.wallet.cashAvailable),
                        style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: AppColors.green)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_method == null ? '' : 'Min ${formatUsd(_minFor(_method!) * 100)} via ${_methods[_method]!.name} · '}'
                    'Max ${formatUsd(s.maxWithdraw * 100)}'
                    '${bp > 0 ? ' · Fee ${s.withdrawFeePercent}%' : ' · No fee'}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            const Text('Where should we send it?', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 10),
            if (methods.isEmpty)
              const AppCard(child: Text('No payment method is available right now.', style: TextStyle(color: AppColors.muted)))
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
              keyboardType: _method == 'paypal' ? TextInputType.emailAddress : TextInputType.text,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => _inputChanged(),
              style: const TextStyle(color: AppColors.text),
              decoration: appInput(
                label: _accountLabel,
                hint: _accountHint,
                icon: _accountIcon,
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
                label: 'Amount (USD)',
                hint: _method == null ? null : 'At least ${_minFor(_method!)}',
                icon: Icons.payments_rounded,
                suffix: TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final maxC = s.maxWithdraw > 0 ? s.maxWithdraw * 100 : _availableC;
                          final v = _availableC < maxC ? _availableC : maxC;
                          _amount.text = centsToStr(v).replaceAll(',', '');
                          _inputChanged();
                        },
                  child: const Text('All'),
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
                    _row('Withdrawal', formatUsd(a)),
                    if (fee > 0) _row('Fee (${s.withdrawFeePercent}%)', '− ${formatUsd(fee)}'),
                    const Divider(color: AppColors.line),
                    _row('You will get', formatUsd(a - fee > 0 ? a - fee : 0), strong: true),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
            AppButton.money(
              label: _pendingKey != null && !_busy ? 'Try again' : 'Withdraw',
              icon: Icons.send_rounded,
              loading: _busy,
              onPressed: methods.isEmpty ? null : _submit,
            ),
            const SizedBox(height: 12),
            const Text(
              'Once submitted, the amount stays "pending" until we review and send it. Crypto sent to a wrong address cannot be recovered — double-check your details.',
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
            Text(info.name,
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: on ? AppColors.text : AppColors.muted)),
            const SizedBox(height: 2),
            Text('Min ${formatUsd(_minFor(m) * 100)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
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
