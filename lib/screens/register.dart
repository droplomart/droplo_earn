import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../main.dart';
import '../theme.dart';
import 'login.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _refer = TextEditingController();
  bool _hide = true;
  bool _loading = false;
  String? _error;
  String? _errorField; // সার্ভার যে ঘরে ভুল বলেছে

  @override
  void dispose() {
    for (final c in [_name, _phone, _password, _confirm, _refer]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorField = null);
    if (!_form.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Api.I.register(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        password: _password.text,
        referCode: _refer.text.trim().toUpperCase(),
      );
      if (!mounted) return;
      final bonus = r.wallet.coins > 0 ? ' আপনি পেয়েছেন ${r.wallet.coins} কয়েন বোনাস!' : '';
      showSnack(context, 'একাউন্ট তৈরি হয়েছে।$bonus');
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _errorField = e.field;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// সার্ভার কোনো ঘরে ভুল বললে সেই ঘরের বর্ডার লাল
  InputDecoration _deco(String field, {required String label, String? hint, IconData? icon, Widget? suffix}) {
    final d = appInput(label: label, hint: hint, icon: icon, suffix: suffix);
    if (_errorField != field) return d;
    return d.copyWith(
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.red),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const Center(child: AppLogo(size: 130)),
                const SizedBox(height: 18),
                const Text('নতুন একাউন্ট',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 6),
                const Text('এক মিনিটে একাউন্ট খুলে কয়েন আয় শুরু করুন',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 24),

                if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],

                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco('name', label: 'আপনার নাম', icon: Icons.person_outline_rounded),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.length < 2 || t.length > 60) return 'নাম ২ থেকে ৬০ অক্ষরের মধ্যে দিন';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco('phone', label: 'মোবাইল নম্বর', hint: '01XXXXXXXXX', icon: Icons.phone_android_rounded),
                  validator: (v) => (v == null || v.trim().length < 11) ? 'সঠিক মোবাইল নম্বর দিন' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: _hide,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco(
                    'password',
                    label: 'পাসওয়ার্ড (কমপক্ষে ৮ অক্ষর)',
                    icon: Icons.lock_outline_rounded,
                    suffix: IconButton(
                      onPressed: () => setState(() => _hide = !_hide),
                      icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: AppColors.muted),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 8) ? 'পাসওয়ার্ড কমপক্ষে ৮ অক্ষরের হতে হবে' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirm,
                  obscureText: _hide,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(color: AppColors.text),
                  decoration: appInput(label: 'পাসওয়ার্ড আবার লিখুন', icon: Icons.lock_reset_rounded),
                  validator: (v) => v != _password.text ? 'দুইটা পাসওয়ার্ড মেলেনি' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _refer,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                    LengthLimitingTextInputFormatter(12),
                  ],
                  onFieldSubmitted: (_) => _submit(),
                  style: const TextStyle(color: AppColors.text, letterSpacing: 1.5),
                  decoration: _deco('refer_code', label: 'রেফার কোড (ঐচ্ছিক)', icon: Icons.card_giftcard_rounded),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'একাউন্ট খুলুন',
                  icon: Icons.person_add_alt_1_rounded,
                  loading: _loading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                          ),
                  child: const Text.rich(TextSpan(children: [
                    TextSpan(text: 'আগেই একাউন্ট আছে? ', style: TextStyle(color: AppColors.muted)),
                    TextSpan(text: 'সাইন ইন', style: TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700)),
                  ])),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
