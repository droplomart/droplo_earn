import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';

/// Daily Quiz: 5 questions, answers checked on the server, once a day.
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  QuizState? _state;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  int _index = 0;
  final Map<int, int> _answers = {};
  QuizResult? _result;
  String? _pendingKey;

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
      final s = await Api.I.quizState();
      if (!mounted) return;
      setState(() {
        _state = s;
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

  Future<void> _submit() async {
    if (_busy) return;
    _pendingKey ??= Api.I.newRequestKey();
    setState(() => _busy = true);
    try {
      final r = await Api.I.submitQuiz(_answers, _pendingKey!);
      _pendingKey = null;
      await DashboardStore.I.refresh();
      if (!mounted) return;
      setState(() => _result = r);
    } on ApiException catch (e) {
      if (!e.isNetwork) _pendingKey = null;
      if (mounted && !e.isUnauthorized) showSnack(context, e.message, error: true);
      if (e.code == 'quiz_done') await _load();
    } catch (_) {
      if (mounted) showSnack(context, 'Something went wrong. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        title: const Text('Daily Quiz', style: TextStyle(fontWeight: FontWeight.w800)),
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

    final s = _state!;
    if (_result != null) {
      final r = _result!;
      return _centerCard(
        icon: Icons.emoji_events_rounded,
        title: '${r.correctCount} of ${r.questionCount} correct!',
        text: r.capped
            ? 'You earned ${fmtInt(r.coinsEarned)} coins (daily limit reached).'
            : 'You earned ${fmtInt(r.coinsEarned)} coins.',
        buttonLabel: 'Collect',
      );
    }
    if (!s.enabled) {
      return _centerCard(
        icon: Icons.quiz_rounded,
        title: 'Daily Quiz',
        text: 'The quiz is closed right now. Come back later!',
        buttonLabel: 'Back',
      );
    }
    if (s.done) {
      return _centerCard(
        icon: Icons.check_circle_rounded,
        title: 'Quiz done for today',
        text: 'You got ${s.correctCount} correct and earned ${fmtInt(s.coinsEarned)} coins. '
            'New questions tomorrow!',
        buttonLabel: 'Back',
      );
    }
    if (s.questions.isEmpty) {
      return _centerCard(
        icon: Icons.quiz_rounded,
        title: 'Daily Quiz',
        text: 'No questions are available right now. Please try again later.',
        buttonLabel: 'Back',
      );
    }

    final q = s.questions[_index];
    final selected = _answers[q.id];
    final isLast = _index == s.questions.length - 1;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            Text('Question ${_index + 1} of ${s.questions.length}',
                style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${fmtInt(s.coinsPerCorrect)} coins per correct answer',
                style: const TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_index + 1) / s.questions.length,
            minHeight: 8,
            backgroundColor: AppColors.line,
            color: AppColors.cyan,
          ),
        ),
        const SizedBox(height: 18),
        AppCard(
          child: Text(q.question,
              style: const TextStyle(
                  fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.text, height: 1.35)),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < q.options.length; i++) ...[
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            onTap: _busy ? null : () => setState(() => _answers[q.id] = i),
            child: Row(
              children: [
                Icon(
                  selected == i
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected == i ? AppColors.cyan : AppColors.muted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(q.options[i],
                      style: TextStyle(
                        color: AppColors.text,
                        fontWeight: selected == i ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 16,
                      )),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            if (_index > 0) ...[
              Expanded(
                child: AppButton(
                  label: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onPressed: _busy ? null : () => setState(() => _index--),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: AppButton(
                label: isLast ? 'Submit answers' : 'Next',
                icon: isLast ? Icons.send_rounded : Icons.arrow_forward_rounded,
                loading: _busy,
                onPressed: selected == null || _busy
                    ? null
                    : () {
                        if (isLast) {
                          _submit();
                        } else {
                          setState(() => _index++);
                        }
                      },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _centerCard({
    required IconData icon,
    required String title,
    required String text,
    required String buttonLabel,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)]),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(icon, color: Colors.white, size: 44),
            ),
            const SizedBox(height: 18),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.text)),
            const SizedBox(height: 10),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 15, height: 1.45)),
            const SizedBox(height: 22),
            AppButton(
              label: buttonLabel,
              icon: Icons.check_circle_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
