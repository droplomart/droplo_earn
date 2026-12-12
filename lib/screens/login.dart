import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../theme.dart';
import 'register.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Api.I.login(phone: _phone.text.trim(), password: _password.text);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'কিছু একটা ভুল হয়েছে। আবার চেষ্টা করুন।');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(size: 150)),
                  const SizedBox(height: 22),
                  const Text('আবার স্বাগতম!',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.text)),
                  const SizedBox(height: 6),
                  const Text('মোবাইল নম্বর আর পাসওয়ার্ড দিয়ে সাইন ইন করুন',
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 28),

                  if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],

                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    style: const TextStyle(color: AppColors.text),
                    decoration: appInput(label: 'মোবাইল নম্বর', hint: '01XXXXXXXXX', icon: Icons.phone_android_rounded),
                    validator: (v) => (v == null || v.trim().length < 11) ? 'সঠিক মোবাইল নম্বর দিন' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: _hide,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _submit(),
                    style: const TextStyle(color: AppColors.text),
                    decoration: appInput(
                      label: 'পাসওয়ার্ড',
                      icon: Icons.lock_outline_rounded,
                      suffix: IconButton(
                        onPressed: () => setState(() => _hide = !_hide),
                        icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: AppColors.muted),
                      ),
                    ),
                    validator: (v) => (v == null || v.isEmpty) ? 'পাসওয়ার্ড দিন' : null,
                  ),
                  const SizedBox(height: 24),
                  AppButton(label: 'সাইন ইন', icon: Icons.login_rounded, loading: _loading, onPressed: _submit),
                  const SizedBox(height: 18),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => Navigator.of(context).pushReplacement(
                              MaterialPageRoute(builder: (_) => const RegisterScreen()),
                            ),
                    child: const Text.rich(TextSpan(children: [
                      TextSpan(text: 'একাউন্ট নেই? ', style: TextStyle(color: AppColors.muted)),
                      TextSpan(
                          text: 'নতুন একাউন্ট খুলুন',
                          style: TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700)),
                    ])),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
