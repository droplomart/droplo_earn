import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';

/// Weekly Leaderboard contest: top 20 earners (Mon-Sun), own rank,
/// contest prizes from server settings (paid manually by admin).
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  LeaderboardData? _data;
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
      final d = await Api.I.leaderboard();
      if (!mounted) return;
      setState(() {
        _data = d;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _loading = false;
      });
    }
  }

  String _medal(int rank) {
    switch (rank) {
      case 1:
        return '🥇';
      case 2:
        return '🥈';
      case 3:
        return '🥉';
      default:
        return '#$rank';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        title: const Text('Weekly Leaderboard',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.cyan));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              AppButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _load),
            ],
          ),
        ),
      );
    }

    final d = _data!;
    return RefreshIndicator(
      color: AppColors.cyan,
      backgroundColor: AppColors.surface,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          AppCard(
            gradient: AppColors.banner,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🏆 Weekly contest',
                    style: TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(height: 6),
                Text(
                  'Earn the most coins this week (${d.weekStart} to ${d.weekEnd}) and win bonus coins!',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.92), height: 1.4),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < d.prizes.length && i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${_medal(i + 1)}  ${fmtInt(d.prizes[i])} coins',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  'Prizes are added by the admin after the week ends.',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Row(
              children: [
                const Icon(Icons.person_rounded, color: AppColors.cyan, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your week',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text)),
                      Text(
                        d.myRank == null
                            ? 'Earn coins to join the leaderboard'
                            : 'You are ranked #${d.myRank}',
                        style: const TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Text('${fmtInt(d.myEarned)} coins',
                    style: const TextStyle(
                        color: AppColors.cyan, fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Top earners',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
          const SizedBox(height: 10),
          if (!d.enabled)
            const AppCard(
              child: Text('The leaderboard is closed right now.',
                  style: TextStyle(color: AppColors.muted)),
            )
          else if (d.top.isEmpty)
            const AppCard(
              child: Text('No earnings yet this week. Be the first!',
                  style: TextStyle(color: AppColors.muted)),
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < d.top.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: AppColors.line),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 44,
                            child: Text(_medal(d.top[i].rank),
                                style: TextStyle(
                                  fontSize: d.top[i].rank <= 3 ? 20 : 14,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.muted,
                                )),
                          ),
                          Expanded(
                            child: Text(
                              d.top[i].isMe ? '${d.top[i].name} (You)' : d.top[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: d.top[i].isMe ? AppColors.cyan : AppColors.text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text('${fmtInt(d.top[i].earned)} coins',
                              style: const TextStyle(
                                  color: AppColors.cyan, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
