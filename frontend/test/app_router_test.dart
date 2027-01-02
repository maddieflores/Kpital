import 'package:flutter_test/flutter_test.dart';
import 'package:finanzas_app/core/routing/app_routes.dart';

void main() {
  group('AppRouter.generateInitialRoutes', () {
    test('preserves forgot-password route without returning to splash', () {
      final routes = AppRouter.generateInitialRoutes(
        AppRoutes.forgotPassword,
        isLoggedIn: false,
        isWeb: true,
      );

      expect(
        routes.map((r) => r.settings.name).toList(),
        [AppRoutes.welcome, AppRoutes.login, AppRoutes.forgotPassword],
      );
    });

    test('preserves login, register, welcome and onboarding when logged out', () {
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.welcome, isLoggedIn: false, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.welcome],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.onboarding, isLoggedIn: false, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.onboarding],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.login, isLoggedIn: false, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.welcome, AppRoutes.login],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.register, isLoggedIn: false, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.welcome, AppRoutes.register],
      );
    });

    test('redirects protected routes to welcome when logged out', () {
      for (final protectedRoute in [
        AppRoutes.dashboard,
        AppRoutes.debts,
        AppRoutes.profile,
        AppRoutes.accounts,
      ]) {
        final routes = AppRouter.generateInitialRoutes(
          protectedRoute,
          isLoggedIn: false,
          isWeb: true,
        );
        expect(routes.map((r) => r.settings.name).toList(), [AppRoutes.welcome]);
      }
    });

    test('preserves dashboard, tabs and sub-screens when logged in', () {
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.dashboard, isLoggedIn: true, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.dashboard],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.debts, isLoggedIn: true, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.debts],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.profile, isLoggedIn: true, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.dashboard, AppRoutes.profile],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.profileDetails, isLoggedIn: true, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.dashboard, AppRoutes.profile, AppRoutes.profileDetails],
      );
    });

    test('skips splash on web root when already logged in, keeps splash on mobile', () {
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.splash, isLoggedIn: true, isWeb: true)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.dashboard],
      );
      expect(
        AppRouter.generateInitialRoutes(AppRoutes.splash, isLoggedIn: true, isWeb: false)
            .map((r) => r.settings.name)
            .toList(),
        [AppRoutes.splash],
      );
    });

    test('normalizes trailing slashes and query parameters', () {
      expect(AppRouter.normalizePath('/forgot-password/'), AppRoutes.forgotPassword);
      expect(AppRouter.normalizePath('/dashboard?tab=1'), AppRoutes.dashboard);
      expect(AppRouter.normalizePath(''), AppRoutes.splash);
    });
  });
}
