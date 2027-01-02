import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/accounts/screens/accounts_manager_screen.dart';
import '../../features/appearance/screens/appearance_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/welcome_screen.dart';
import '../../features/inventory/screens/inventory_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/pricing_ai/pricing_calculator_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/screens/user_profile_details_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/transactions/screens/expenses_analytics_screen.dart';
import '../../features/transactions/screens/transactions_screen.dart';
import '../../main.dart';

class AppRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String welcome = '/welcome';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String dashboard = '/dashboard';
  static const String pricing = '/pricing';
  static const String debts = '/debts';
  static const String trends = '/trends';
  static const String pricingCalculator = '/pricing-calculator';
  static const String profile = '/profile';
  static const String profileDetails = '/profile/details';
  static const String accounts = '/accounts';
  static const String transactions = '/transactions';
  static const String analytics = '/analytics';
  static const String inventory = '/inventory';
  static const String appearance = '/appearance';

  static const List<String> mainTabRoutes = [
    dashboard,
    pricing,
    debts,
    trends,
  ];
}

class AppRouter {
  static String normalizePath(String? rawRoute) {
    if (rawRoute == null || rawRoute.trim().isEmpty) {
      return AppRoutes.splash;
    }
    final uri = Uri.tryParse(rawRoute.trim());
    var path = uri?.path ?? AppRoutes.splash;
    if (path.isEmpty) return AppRoutes.splash;
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path;
  }

  static void syncWebUrl(String routeName, {bool replace = true}) {
    if (!kIsWeb) return;
    SystemNavigator.routeInformationUpdated(
      uri: Uri.parse(routeName),
      replace: replace,
    );
  }

  static void _scheduleWebUrlSync(String routeName) {
    if (!kIsWeb) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      syncWebUrl(routeName, replace: true);
    });
  }

  static Route<dynamic> generateRoute(RouteSettings settings) {
    final path = normalizePath(settings.name);
    final normalizedSettings = RouteSettings(
      name: path,
      arguments: settings.arguments,
    );

    switch (path) {
      case AppRoutes.splash:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const SplashScreen(),
        );
      case AppRoutes.onboarding:
        return PageRouteBuilder(
          settings: normalizedSettings,
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (context, animation, secondaryAnimation) =>
              const OnboardingScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        );
      case AppRoutes.welcome:
        return PageRouteBuilder(
          settings: normalizedSettings,
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (context, animation, secondaryAnimation) =>
              const WelcomeScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            );
          },
        );
      case AppRoutes.login:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const LoginScreen(),
        );
      case AppRoutes.register:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const RegisterScreen(),
        );
      case AppRoutes.forgotPassword:
        final initialIdentifier = settings.arguments is String
            ? settings.arguments as String
            : '';
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => ForgotPasswordScreen(
            initialIdentifier: initialIdentifier,
          ),
        );
      case AppRoutes.dashboard:
        return _buildMainTabRoute(normalizedSettings, 0);
      case AppRoutes.pricing:
        return _buildMainTabRoute(normalizedSettings, 1);
      case AppRoutes.debts:
        return _buildMainTabRoute(normalizedSettings, 2);
      case AppRoutes.trends:
        return _buildMainTabRoute(normalizedSettings, 3);
      case AppRoutes.pricingCalculator:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const PricingCalculatorScreen(),
        );
      case AppRoutes.profile:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const ProfileScreen(),
        );
      case AppRoutes.profileDetails:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const UserProfileDetailsScreen(),
        );
      case AppRoutes.accounts:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const AccountsManagerScreen(),
        );
      case AppRoutes.transactions:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const TransactionsScreen(),
        );
      case AppRoutes.analytics:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const ExpensesAnalyticsScreen(),
        );
      case AppRoutes.inventory:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const InventoryScreen(),
        );
      case AppRoutes.appearance:
        return MaterialPageRoute(
          settings: normalizedSettings,
          builder: (_) => const AppearanceScreen(),
        );
      default:
        return MaterialPageRoute(
          settings: const RouteSettings(name: AppRoutes.welcome),
          builder: (_) => const WelcomeScreen(),
        );
    }
  }

  static Route<dynamic> _buildMainTabRoute(RouteSettings settings, int index) {
    return PageRouteBuilder(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (context, animation, secondaryAnimation) =>
          MainNavigationScreen(initialIndex: index),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );
  }

  static List<Route<dynamic>> generateInitialRoutes(
    String initialRouteName, {
    required bool isLoggedIn,
    bool isWeb = kIsWeb,
  }) {
    final path = normalizePath(initialRouteName);

    // Ruta raíz "/"
    if (path == AppRoutes.splash) {
      if (isWeb && isLoggedIn) {
        _scheduleWebUrlSync(AppRoutes.dashboard);
        return [
          generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
        ];
      }
      return [
        generateRoute(const RouteSettings(name: AppRoutes.splash)),
      ];
    }

    // Rutas públicas de autenticación / onboarding
    switch (path) {
      case AppRoutes.onboarding:
        if (isLoggedIn) {
          _scheduleWebUrlSync(AppRoutes.dashboard);
          return [
            generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          ];
        }
        return [
          generateRoute(const RouteSettings(name: AppRoutes.onboarding)),
        ];
      case AppRoutes.welcome:
        if (isLoggedIn) {
          _scheduleWebUrlSync(AppRoutes.dashboard);
          return [
            generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          ];
        }
        return [
          generateRoute(const RouteSettings(name: AppRoutes.welcome)),
        ];
      case AppRoutes.login:
        if (isLoggedIn) {
          _scheduleWebUrlSync(AppRoutes.dashboard);
          return [
            generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          ];
        }
        return [
          generateRoute(const RouteSettings(name: AppRoutes.welcome)),
          generateRoute(const RouteSettings(name: AppRoutes.login)),
        ];
      case AppRoutes.register:
        if (isLoggedIn) {
          _scheduleWebUrlSync(AppRoutes.dashboard);
          return [
            generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          ];
        }
        return [
          generateRoute(const RouteSettings(name: AppRoutes.welcome)),
          generateRoute(const RouteSettings(name: AppRoutes.register)),
        ];
      case AppRoutes.forgotPassword:
        return [
          generateRoute(const RouteSettings(name: AppRoutes.welcome)),
          generateRoute(const RouteSettings(name: AppRoutes.login)),
          generateRoute(const RouteSettings(name: AppRoutes.forgotPassword)),
        ];
    }

    // Rutas protegidas que requieren sesión iniciada
    if (!isLoggedIn) {
      _scheduleWebUrlSync(AppRoutes.welcome);
      return [
        generateRoute(const RouteSettings(name: AppRoutes.welcome)),
      ];
    }

    switch (path) {
      case AppRoutes.dashboard:
      case AppRoutes.pricing:
      case AppRoutes.debts:
      case AppRoutes.trends:
        return [
          generateRoute(RouteSettings(name: path)),
        ];
      case AppRoutes.profile:
      case AppRoutes.accounts:
      case AppRoutes.transactions:
      case AppRoutes.analytics:
      case AppRoutes.inventory:
      case AppRoutes.appearance:
      case AppRoutes.pricingCalculator:
        return [
          generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          generateRoute(RouteSettings(name: path)),
        ];
      case AppRoutes.profileDetails:
        return [
          generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
          generateRoute(const RouteSettings(name: AppRoutes.profile)),
          generateRoute(const RouteSettings(name: AppRoutes.profileDetails)),
        ];
      default:
        _scheduleWebUrlSync(AppRoutes.dashboard);
        return [
          generateRoute(const RouteSettings(name: AppRoutes.dashboard)),
        ];
    }
  }
}
