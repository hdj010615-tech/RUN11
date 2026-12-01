import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/main_shell/home_welcome_screen.dart';
import '../../features/main_shell/main_tab_screen.dart';
import '../../features/mypage/models/mypage_summary.dart';
import '../../features/mypage/screens/mypage_screen.dart';
import '../../features/mypage/screens/run_detail_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authProvider);

  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (loc == '/splash') return null;

      final isLoggedIn = authState.isAuthenticated;
      final isAuthRoute = loc == '/login' || loc == '/signup';

      if (!isLoggedIn && !isAuthRoute) return '/login';
      if (isLoggedIn && isAuthRoute) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (_, __) => const SignupScreen()),
      GoRoute(path: '/home', builder: (_, __) => const HomeWelcomeScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainTabScreen(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/mypage',
                builder: (_, __) => const MyPageScreen(),
                routes: [
                  GoRoute(
                    path: 'run-detail',
                    builder: (_, state) =>
                        RunDetailScreen(run: state.extra as RunRecordItem),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/running',
                builder: (context, __) => Scaffold(
                  appBar: AppBar(
                    leading: IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => context.go('/home'),
                    ),
                    title: const Text('개인 러닝'),
                  ),
                  body: const Center(child: Text('2주차 구현 예정: 개인 러닝 & Mock 패널')),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/raid',
                builder: (_, __) => const _RaidPlaceholderScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _RaidPlaceholderScreen extends ConsumerWidget {
  const _RaidPlaceholderScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(authProvider).user?.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/home'),
        ),
        title: const Text('보스 레이드'),
      ),
      body: const Center(child: Text('3주차 구현 예정: Socket.io 실시간 레이드')),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () {},
              backgroundColor: const Color(0xFFD67272),
              icon: const Icon(Icons.add),
              label: const Text('레이드 개설'),
            )
          : null,
    );
  }
}