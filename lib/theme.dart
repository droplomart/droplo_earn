import 'package:flutter/material.dart';

/// DROPLO EARN — colors, theme and small reusable widgets.
///
/// Flutter's component theme classes (CardTheme, InputDecorationTheme, etc.)
/// change names between versions, so instead of using them we build our own
/// widgets (AppCard, AppButton, appInput) — they work on any stable Flutter.
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF0B1226);
  static const Color surface = Color(0xFF121B36);
  static const Color surface2 = Color(0xFF17224A);
  static const Color line = Color(0xFF22305A);
  static const Color input = Color(0xFF0E1631);

  static const Color text = Color(0xFFE6ECFF);
  static const Color muted = Color(0xFF8A97B8);

  static const Color cyan = Color(0xFF22D3EE);
  static const Color teal = Color(0xFF14B8A6);
  static const Color green = Color(0xFF22C55E); // money / Withdraw only
  static const Color red = Color(0xFFEF4444);
  static const Color amber = Color(0xFFF59E0B);
  static const Color purple = Color(0xFFA78BFA); // banner / wheel

  static const Color onAccent = Color(0xFF06101F); // text on cyan/green

  static const LinearGradient primary = LinearGradient(
    colors: [cyan, teal],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient money = LinearGradient(
    colors: [Color(0xFF34D399), green],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient banner = LinearGradient(
    colors: [Color(0xFF7C3AED), purple, cyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient header = LinearGradient(
    colors: [Color(0xFF16245A), Color(0xFF0E1838)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: AppColors.cyan,
      onPrimary: AppColors.onAccent,
      secondary: AppColors.teal,
      onSecondary: AppColors.onAccent,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.red,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      dividerColor: AppColors.line,
      splashFactory: InkRipple.splashFactory,
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.cyan,
        selectionHandleColor: AppColors.cyan,
      ),
    );
  }
}

/// Shared input field style
InputDecoration appInput({
  required String label,
  String? hint,
  IconData? icon,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: icon == null ? null : Icon(icon, color: AppColors.muted),
    suffixIcon: suffix,
    filled: true,
    fillColor: AppColors.input,
    labelStyle: const TextStyle(color: AppColors.muted),
    floatingLabelStyle: const TextStyle(color: AppColors.cyan),
    hintStyle: TextStyle(color: AppColors.muted.withValues(alpha: 0.6)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: border(AppColors.line),
    enabledBorder: border(AppColors.line),
    focusedBorder: border(AppColors.cyan, 1.6),
    errorBorder: border(AppColors.red),
    focusedErrorBorder: border(AppColors.red, 1.6),
    errorStyle: const TextStyle(color: AppColors.red),
  );
}

/// Rounded-corner card
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
    this.onTap,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? AppColors.surface : null,
        gradient: gradient,
        borderRadius: radius,
        border: Border.all(color: AppColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Gradient button. When loading = true it cannot be tapped and shows a spinner.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.gradient = AppColors.primary,
    this.icon,
    this.height = 54,
  });

  /// Green — money buttons only
  const AppButton.money({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.height = 54,
  }) : gradient = AppColors.money;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Gradient gradient;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(16);
    return Opacity(
      opacity: enabled || loading ? 1 : 0.5,
      child: Container(
        height: height,
        decoration: BoxDecoration(gradient: gradient, borderRadius: radius),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.6, color: AppColors.onAccent),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: AppColors.onAccent, size: 20),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          label,
                          style: const TextStyle(
                            color: AppColors.onAccent,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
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

/// Red error box (for showing server messages)
class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(color: AppColors.text))),
        ],
      ),
    );
  }
}

/// Small message at the bottom
void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: AppColors.text)),
        backgroundColor: error ? const Color(0xFF3A1420) : AppColors.surface2,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: error ? AppColors.red : AppColors.line),
        ),
      ),
    );
}

/// Coin icon (small golden circle)
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Color(0xFFFDE68A), Color(0xFFF59E0B)]),
      ),
      child: Icon(Icons.star_rounded, size: size * 0.62, color: const Color(0xFF7C4A03)),
    );
  }
}
