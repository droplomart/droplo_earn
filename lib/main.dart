import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'config.dart';
import 'screens/earn.dart';
import 'screens/home.dart';
import 'screens/invite.dart';
import 'push.dart';
import 'screens/login.dart';
import 'screens/notifications.dart';
import 'screens/profile.dart';
import 'screens/register.dart';
import 'screens/wallet.dart';
import 'store.dart';
import 'theme.dart';

/// For navigation from any screen (send to login when the session ends)
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ads are initialized lazily on first rewarded load (see spin/home),
  // never at startup, so an ads failure cannot crash app launch.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await Api.I.init();
  // Push init is guarded inside Push: missing Firebase config or
  // Play services (emulator) must never block or crash launch.
  await Push.I.init();
  runApp(const DroploEarnApp());
}

class DroploEarnApp extends StatefulWidget {
  const DroploEarnApp({super.key});

  @override
  State<DroploEarnApp> createState() => _DroploEarnAppState();
}

class _DroploEarnAppState extends State<DroploEarnApp> {
  @override
  void initState() {
    super.initState();
    Api.I.loggedIn.addListener(_onAuthChanged);
    Push.I.onOpenNotifications = _openNotifications;
    Push.I.foreground.addListener(_onForegroundPush);
  }

  void _openNotifications() {
    if (!Api.I.hasToken) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  void _onForegroundPush() {
    final msg = Push.I.foreground.value;
    final ctx = navigatorKey.currentContext;
    if (msg == null || ctx == null) return;
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg.body.isEmpty ? msg.title : '${msg.title}\n${msg.body}',
            style: const TextStyle(color: AppColors.text)),
        backgroundColor: AppColors.surface2,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.cyan),
        ),
        action: SnackBarAction(
          label: 'View',
          textColor: AppColors.cyan,
          onPressed: _openNotifications,
        ),
      ));
  }

  @override
  void dispose() {
    Api.I.loggedIn.removeListener(_onAuthChanged);
    Push.I.foreground.removeListener(_onForegroundPush);
    super.dispose();
  }

  /// When the token is revoked (401 or logout), go to login from any screen
  void _onAuthChanged() {
    if (Api.I.loggedIn.value) return;
    DashboardStore.I.clear(); // wipe the previous user's data
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: AppTheme.dark,
      home: const SplashScreen(),
    );
  }
}

// =====================================================================
// Splash
// =====================================================================
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), _go);
  }

  void _go() {
    if (!mounted) return;
    final Widget next;
    if (!Api.I.onboarded) {
      next = const OnboardingScreen();
    } else if (Api.I.hasToken) {
      next = const HomeShell();
    } else {
      next = const LoginScreen();
    }
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, __, ___) => next,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.1,
            colors: [Color(0xFF16305E), AppColors.bg],
          ),
        ),
        child: Center(
          child: ScaleTransition(
            scale: CurvedAnimation(parent: _c, curve: Curves.easeOutBack),
            child: FadeTransition(
              opacity: _c,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(size: 210),
                  const SizedBox(height: 14),
                  const Text('Do tasks, earn coins', style: TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// App logo (assets/logo.png)
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.18),
        boxShadow: [BoxShadow(color: AppColors.cyan.withValues(alpha: 0.35), blurRadius: 30, spreadRadius: 2)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.18),
        child: Image.asset('assets/logo.png', fit: BoxFit.cover),
      ),
    );
  }
}

// =====================================================================
// Onboarding (first run only)
// =====================================================================
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  static const _slides = [
    (
      icon: Icons.task_alt_rounded,
      title: 'Small tasks, real coins',
      text: 'Daily check-in, easy tasks and Lucky Spin — every one adds coins to your wallet.',
      gradient: AppColors.primary,
    ),
    (
      icon: Icons.account_balance_wallet_rounded,
      title: 'Withdraw to PayPal, Binance or Bitcoin',
      text: 'Convert 5,000 coins to \$1. Once your balance is enough, withdraw — after review the money goes straight to your account.',
      gradient: AppColors.money,
    ),
  ];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish(Widget next) async {
    await Api.I.setOnboarded();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _finish(const LoginScreen()),
                child: const Text('Skip', style: TextStyle(color: AppColors.muted)),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: s.gradient,
                            boxShadow: [
                              BoxShadow(color: AppColors.cyan.withValues(alpha: 0.25), blurRadius: 50, spreadRadius: 4),
                            ],
                          ),
                          child: Icon(s.icon, size: 96, color: AppColors.onAccent),
                        ),
                        const SizedBox(height: 40),
                        Text(s.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.text)),
                        const SizedBox(height: 12),
                        Text(s.text,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 15, height: 1.5, color: AppColors.muted)),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_slides.length, (i) {
                final on = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: on ? 26 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: on ? AppColors.cyan : AppColors.line,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
              child: last
                  ? AppButton(label: 'Get started', icon: Icons.bolt_rounded, onPressed: () => _finish(const RegisterScreen()))
                  : AppButton(
                      label: 'Next',
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () => _page.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut),
                    ),
            ),
            TextButton(
              onPressed: () => _finish(const LoginScreen()),
              child: const Text.rich(TextSpan(children: [
                TextSpan(text: 'Already have an account? ', style: TextStyle(color: AppColors.muted)),
                TextSpan(text: 'Sign in', style: TextStyle(color: AppColors.cyan, fontWeight: FontWeight.w700)),
              ])),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Five-tab shell
// =====================================================================
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  static const _tabs = [
    (icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Home'),
    (icon: Icons.monetization_on_outlined, active: Icons.monetization_on_rounded, label: 'Earn'),
    (icon: Icons.account_balance_wallet_outlined, active: Icons.account_balance_wallet_rounded, label: 'Wallet'),
    (icon: Icons.group_add_outlined, active: Icons.group_add_rounded, label: 'Invite'),
    (icon: Icons.person_outline_rounded, active: Icons.person_rounded, label: 'Profile'),
  ];

  /// Bumped when returning to the Wallet tab -> wallet refreshes its data
  final ValueNotifier<int> _walletTick = ValueNotifier<int>(0);

  late final List<Widget> _pages = [
    HomeScreen(onOpenTab: _openTab),
    const EarnScreen(),
    WalletScreen(reload: _walletTick),
    const InviteScreen(),
    const ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DashboardStore.I.refresh();
    // Permission prompt + token registration only after login.
    Push.I.syncAfterLogin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _walletTick.dispose();
    super.dispose();
  }

  /// Refresh data after a link task or when returning from another app
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      DashboardStore.I.refreshIfStale(const Duration(seconds: 5));
      Push.I.refreshUnread();
    }
  }

  void _openTab(int i) {
    setState(() => _tab = i);
    if (i == 2) {
      _walletTick.value++; // the wallet decides itself whether to refresh
    } else {
      DashboardStore.I.refreshIfStale();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: _pages),
      bottomNavigationBar: _BottomBar(
        index: _tab,
        items: _tabs,
        onTap: _openTab,
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.items, required this.onTap});

  final int index;
  final List<({IconData icon, IconData active, String label})> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0E1631),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: List.generate(items.length, (i) {
              final it = items[i];
              final on = i == index;
              return Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: on ? AppColors.primary : null,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(on ? it.active : it.icon,
                            size: 22, color: on ? AppColors.onAccent : AppColors.muted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        it.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: on ? AppColors.cyan : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
