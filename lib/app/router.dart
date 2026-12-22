import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/navigation_key.dart';
import '../core/providers.dart';
import '../core/utils/login_redirect.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/screens/forgot_password_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/signup_screen.dart';
import '../features/measurements/measurements_screen.dart';
import '../features/onboarding/screens/onboarding_screen.dart';
import '../features/home/home_shell.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/tracking/tracking_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/exercises/pages/exercises_screen.dart';
import '../features/exercises/pages/exercise_details/exercise_details_screen.dart';
import '../features/diet_suggestion/diet_suggestion_screen.dart';
import '../features/food_recommendation/food_recommendation_screen.dart';
import '../features/profile/pages/profile_screen.dart';
import '../features/social/social_screen.dart';
import '../features/social/chat/chat_thread_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/wellness_reminders_screen.dart';
import '../features/tracking/workouts/pages/active_workout_page.dart';

/// Notifies go_router whenever auth or profile state changes, so its
/// [redirect] callback is re-evaluated (e.g. right after sign-in or once
/// onboarding finishes writing the profile document).
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(authStateProvider, (_, __) => notifyListeners());
    ref.listen(userProfileProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);
  // Signing out shouldn't send the next person to sign in on this device to
  // the previous person's last page, so only a fresh visit is remembered.
  var wasSignedIn = false;

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/dashboard',
    refreshListenable: refreshNotifier,
    // Covers unknown routes (e.g. a stale deep link, or a typed/bookmarked
    // URL on web — Firebase Hosting rewrites every path to this app) with a
    // real screen instead of go_router's default error page.
    errorBuilder: (context, state) => const _NotFoundScreen(),
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final user = authState.valueOrNull;
      final isLoggedIn = user != null;

      const loggingInRoutes = ['/login', '/signup', '/forgot-password'];
      final goingToAuthRoute = loggingInRoutes.contains(state.matchedLocation);

      if (!isLoggedIn) {
        if (goingToAuthRoute) return null;
        return wasSignedIn ? '/login' : loginLocationFor(state.uri);
      }
      wasSignedIn = true;

      if (goingToAuthRoute) return afterLoginLocation(state.uri);

      // Gate everything except /onboarding behind a completed profile.
      final profileState = ref.read(userProfileProvider);
      final hasProfile = profileState.valueOrNull != null;
      final profileLoaded = !profileState.isLoading;

      if (profileLoaded &&
          !hasProfile &&
          state.matchedLocation != '/onboarding') {
        return '/onboarding';
      }
      if (hasProfile && state.matchedLocation == '/onboarding') {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      // Deep-link target for the "workout in progress" notification (tap or
      // Resume) — loads the persisted draft rather than seeding fresh.
      GoRoute(
        path: '/active-workout',
        builder:
            (context, state) => const ActiveWorkoutPage(restoreDraft: true),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const AnalyticsScreen(),
          ),
          GoRoute(
            path: '/tracking',
            builder: (context, state) => const TrackingScreen(),
          ),
          GoRoute(
            path: '/exercises',
            builder: (context, state) => const ExercisesScreen(),
          ),
          GoRoute(
            path: '/exercises/:id',
            builder:
                (context, state) => ExerciseDetailsScreen(
                  exerciseId: state.pathParameters['id']!,
                ),
          ),
          GoRoute(
            path: '/wellness-reminders',
            builder: (context, state) => const WellnessRemindersScreen(),
          ),
          GoRoute(
            path: '/expenses',
            builder: (context, state) => const ExpensesScreen(),
          ),
          GoRoute(
            path: '/diet-suggestion',
            builder: (context, state) => const DietSuggestionScreen(),
          ),
          GoRoute(
            path: '/food-recommendation',
            builder: (context, state) => const FoodRecommendationScreen(),
          ),
          GoRoute(
            path: '/social',
            builder: (context, state) => const SocialScreen(),
          ),
          GoRoute(
            path: '/social/chat/:chatId',
            builder:
                (context, state) =>
                    ChatThreadScreen(chatId: state.pathParameters['chatId']!),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/measurements',
            builder: (context, state) => const MeasurementsScreen(),
          ),
          GoRoute(
            path: '/admin',
            builder: (context, state) => const AdminScreen(),
          ),
        ],
      ),
    ],
  );
});

class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off, size: 48),
            const SizedBox(height: 16),
            const Text('Page not found'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/dashboard'),
              child: const Text('Go to dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
