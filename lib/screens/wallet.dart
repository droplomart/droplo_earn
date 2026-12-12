import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../money.dart';
import '../store.dart';
import '../theme.dart';
import 'convert.dart';
import 'home.dart';
import 'withdraw.dart';

/// Wallet tab — balances, convert/withdraw, withdrawal history, transactions
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key, required this.reload});

  /// main.dart bumps this when returning to the tab -> refresh data
  final ValueListenable<int> reload;

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final DashboardStore store = DashboardStore.I;

  WalletPage? _first;          // first page (balances + withdrawal list come from here)
  final List<Txn> _items = [];
  int _page = 1;
  int _totalPages = 1;
  String? _type;               // null = all, 'coin', 'cash'
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  DateTime? _loadedAt;

  @override
  void initState() {
    super.initState();
    widget.reload.addListener(_onReloadSignal);
    _load();
  }

  @override
  void dispose() {
    widget.reload.removeListener(_onReloadSignal);
    super.dispose();
  }

  void _onReloadSignal() {
    final t = _loadedAt;
    if (t == null || DateTime.now().difference(t) > const Duration(seconds: 10)) _load();
    store.refreshIfStale();
  }

  /// Reload from the first page
  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await Api.I.wallet(page: 1, type: _type);
      if (!mounted) return;
      setState(() {
        _first = p;
        _items
          ..clear()
          ..addAll(p.items);
        _page = p.page;
        _totalPages = p.totalPages;
        _loadedAt = DateTime.now();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final p = await Api.I.wallet(page: _page + 1, type: _type);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _page = p.page;
        _totalPages = p.totalPages;
      });
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setFilter(String? type) {
    if (_type == type) return;
    setState(() => _type = type);
    _load();
  }

  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => screen));
    if (changed == true) {
      _load();
      store.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final first = _first;
          if (first == null) {
            if (_error != null && !_loading) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ErrorBox(_error!),
                    const SizedBox(height: 16),
                    SizedBox(width: 200, child: AppButton(label: 'Try again', onPressed: _load)),
                  ]),
                ),
              );
            }
            return const Center(child: CircularProgressIndicator(color: AppColors.cyan));
          }

          final w = first.wallet;
          final s = store.data?.settings;
          final convertOn = s?.convertEnabled ?? true; // conversion is on by default
          final withdrawOn = (s?.withdrawEnabled ?? false) && (s?.withdrawMethods.isNotEmpty ?? false);

          return RefreshIndicator(
            color: AppColors.cyan,
            backgroundColor: AppColors.surface,
            onRefresh: () async {
              await Future.wait([_load(), store.refresh()]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                const Text('Wallet', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.text)),
                const SizedBox(height: 14),

                _BalanceSummary(wallet: w),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: convertOn ? 'Coins \u2192 USD' : 'Coming soon',
                        icon: Icons.swap_horiz_rounded,
                        height: 50,
                        onPressed: convertOn && s != null
                            ? () => _open(ConvertScreen(wallet: w, settings: s!))
                            : () => showSnack(context, s == null ? 'Please wait for your data to load.' : 'Converting coins to USD is coming soon.'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton.money(
                        label: withdrawOn ? 'Withdraw' : 'Withdrawals closed',
                        icon: Icons.account_balance_wallet_rounded,
                        height: 50,
                        onPressed: withdrawOn && s != null ? () => _open(WithdrawScreen(wallet: w, settings: s!)) : null,
                      ),
                    ),
                  ],
                ),

                if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],

                if (first.withdrawals.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Text('Withdrawal requests',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
                  const SizedBox(height: 10),
                  for (final wd in first.withdrawals) ...[
                    WithdrawalCard(w: wd),
                    const SizedBox(height: 8),
                  ],
                ],
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Transactions',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
                    ),
                    _FilterChip(label: 'All', on: _type == null, onTap: () => _setFilter(null)),
                    const SizedBox(width: 6),
                    _FilterChip(label: 'Coins', on: _type == 'coin', onTap: () => _setFilter('coin')),
                    const SizedBox(width: 6),
                    _FilterChip(label: 'Cash', on: _type == 'cash', onTap: () => _setFilter('cash')),
                  ],
                ),
                const SizedBox(height: 10),
                if (_loading && _items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator(color: AppColors.cyan)),
                  )
                else if (_items.isEmpty)
                  const AppCard(child: Text('No transactions yet.', style: TextStyle(color: AppColors.muted)))
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < _items.length; i++) ...[
                          if (i > 0) const Divider(height: 1, color: AppColors.line),
                          TxnTile(txn: _items[i]),
                        ],
                      ],
                    ),
                  ),

                if (_page < _totalPages) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.cyan,
                        side: const BorderSide(color: AppColors.line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                      onPressed: _loadingMore ? null : _loadMore,
                      child: _loadingMore
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text('Show more (page ${_page + 1}/$_totalPages)'),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BalanceSummary extends StatelessWidget {
  const _BalanceSummary({required this.wallet});
  final Wallet wallet;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.header,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Coins', style: TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Row(children: [
                      const CoinIcon(size: 24),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(fmtInt(wallet.coins),
                              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.text)),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
              Container(width: 1, height: 48, color: AppColors.line),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Available to withdraw', style: TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatUsdString(wallet.cashAvailable),
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.green)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _mini('Pending', formatUsdString(wallet.cashHeld), AppColors.amber)),
              Expanded(child: _mini('Total received', formatUsdString(wallet.cashPaid), AppColors.teal)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mini(String label, String value, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15)),
        ],
      );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          gradient: on ? AppColors.primary : null,
          color: on ? null : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? Colors.transparent : AppColors.line),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? AppColors.onAccent : AppColors.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
      ),
    );
  }
}

/// One withdrawal request card
class WithdrawalCard extends StatelessWidget {
  const WithdrawalCard({super.key, required this.w});
  final Withdrawal w;
  static const _methodName = {'paypal': 'PayPal', 'binance': 'Binance (USDT)', 'bitcoin': 'Bitcoin'};

  ({String label, Color color}) get _status {
    switch (w.status) {
      case 'pending':
        return (label: 'Pending', color: AppColors.amber);
      case 'approved':
        return (label: 'Approved — sending', color: AppColors.cyan);
      case 'paid':
        return (label: 'Sent ✓', color: AppColors.green);
      case 'rejected':
        return (label: 'Cancelled', color: AppColors.red);
      default:
        return (label: w.status, color: AppColors.muted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(formatUsdString(w.amount),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.text)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${_methodName[w.method] ?? w.method} · ${w.accountNumber}', maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: st.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: st.color.withValues(alpha: 0.5)),
                ),
                child: Text(st.label, style: TextStyle(color: st.color, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            w.fee != '0.00' ? 'Fee ${formatUsdString(w.fee)} · You get ${formatUsdString(w.netAmount)} · ${fmtDate(w.createdAt)}' : fmtDate(w.createdAt),
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
          if (w.status == 'paid' && (w.payoutTxnId ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('TrxID: ${w.payoutTxnId}',
                style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, fontSize: 13)),
          ],
          if (w.status == 'rejected' && (w.reason ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Reason: ${w.reason} — the money was returned to your balance.',
                style: const TextStyle(color: AppColors.red, fontSize: 13)),
          ],
        ],
      ),
    );
  }
}
