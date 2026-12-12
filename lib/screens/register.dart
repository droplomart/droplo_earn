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
  String? _errorField; // field the server complained about

  /// (name, ISO2 code) — Bangladesh first as the default, then common countries.
  static const _countries = <(String, String)>[
    ('Bangladesh', 'BD'),
    ('India', 'IN'),
    ('Pakistan', 'PK'),
    ('Nepal', 'NP'),
    ('Sri Lanka', 'LK'),
    ('United Arab Emirates', 'AE'),
    ('Saudi Arabia', 'SA'),
    ('Qatar', 'QA'),
    ('Kuwait', 'KW'),
    ('Oman', 'OM'),
    ('Bahrain', 'BH'),
    ('Malaysia', 'MY'),
    ('Singapore', 'SG'),
    ('Indonesia', 'ID'),
    ('Philippines', 'PH'),
    ('Vietnam', 'VN'),
    ('Thailand', 'TH'),
    ('Myanmar', 'MM'),
    ('Cambodia', 'KH'),
    ('China', 'CN'),
    ('Japan', 'JP'),
    ('South Korea', 'KR'),
    ('Australia', 'AU'),
    ('New Zealand', 'NZ'),
    ('United Kingdom', 'GB'),
    ('Ireland', 'IE'),
    ('Germany', 'DE'),
    ('France', 'FR'),
    ('Spain', 'ES'),
    ('Italy', 'IT'),
    ('Netherlands', 'NL'),
    ('Sweden', 'SE'),
    ('Norway', 'NO'),
    ('Poland', 'PL'),
    ('Turkey', 'TR'),
    ('Egypt', 'EG'),
    ('Nigeria', 'NG'),
    ('Kenya', 'KE'),
    ('South Africa', 'ZA'),
    ('Ghana', 'GH'),
    ('United States', 'US'),
    ('Canada', 'CA'),
    ('Mexico', 'MX'),
    ('Brazil', 'BR'),
    ('Argentina', 'AR'),
  ];

  String _countryCode = 'BD';

  /// International phone: optional leading +, 7-15 digits (spaces/dashes ignored).
  static String _cleanPhone(String v) => v.replaceAll(RegExp(r'[\s-]'), '');
  static bool _validPhone(String v) => RegExp(r'^\+?\d{7,15}$').hasMatch(_cleanPhone(v));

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
        phone: _cleanPhone(_phone.text.trim()),
        password: _password.text,
        referCode: _refer.text.trim().toUpperCase(),
        countryCode: _countryCode,
      );
      if (!mounted) return;
      final bonus = r.wallet.coins > 0 ? ' You received a ${r.wallet.coins} coin bonus!' : '';
      showSnack(context, 'Account created.$bonus');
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
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// If the server flags a field, that field gets a red border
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
                const Text('Create account',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.text)),
                const SizedBox(height: 6),
                const Text('Open an account in a minute and start earning coins',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 24),

                if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],

                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco('name', label: 'Your name', icon: Icons.person_outline_rounded),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.length < 2 || t.length > 60) return 'Name must be 2 to 60 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _countryCode,
                  isExpanded: true,
                  dropdownColor: AppColors.surface,
                  iconEnabledColor: AppColors.muted,
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco('country_code', label: 'Country', icon: Icons.public_rounded),
                  items: _countries
                      .map((c) => DropdownMenuItem<String>(value: c.$2, child: Text('${c.$1} (${c.$2})')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _countryCode = v);
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  style: const TextStyle(color: AppColors.text),
                  decoration: _deco('phone', label: 'Phone number', hint: '+8801XXXXXXXXX or your number', icon: Icons.phone_android_rounded),
                  validator: (v) => (v == null || !_validPhone(v)) ? 'Enter a valid phone number' : null,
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
                    label: 'Password (at least 8 characters)',
                    icon: Icons.lock_outline_rounded,
                    suffix: IconButton(
                      onPressed: () => setState(() => _hide = !_hide),
                      icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: AppColors.muted),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 8) ? 'Password must be at least 8 characters' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirm,
                  obscureText: _hide,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(color: AppColors.text),
                  decoration: appInput(label: 'Repeat password', icon: Icons.lock_reset_rounded),
                  validator: (v) => v != _password.text ? 'Passwords do not match' : null,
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
                  decoration: _deco('refer_code', label: 'Referral code (optional)', icon: Icons.card_giftcard_rounded),
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Create account',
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
                    TextSpan(text: 'Already have an account? ', style: TextStyle(color: AppColors.muted)),
                    TextSpan(text: 'Sign in', style: TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700)),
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
