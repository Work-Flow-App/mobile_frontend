import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_frontend/models/auth/auth_state.dart';
import 'package:mobile_frontend/providers/auth/auth_notifier.dart';
import 'package:mobile_frontend/routes/app_router.dart';
import 'package:mobile_frontend/services/notification/notification_navigation.dart';
import 'package:mobile_frontend/services/notification/notification_runtime.dart';
import 'package:mobile_frontend/theme/app_theme.dart';

/// A single app-scope notification coordinator survives page navigation.
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final runtime = ref.read(notificationRuntimeProvider);
      await runtime.configure(
        canBufferTap: () {
          final status = ref.read(authNotifierProvider).status;
          return status == AuthStatus.initial ||
              status == AuthStatus.authenticated;
        },
        onOpen: (notification) async {
          if (!mounted) return;
          await WorkerNotificationNavigation.open(
            router: ref.read(routerProvider),
            notification: notification,
            ref: ref,
          );
        },
        onForceLogout: () async {
          if (!mounted) return;
          await ref
              .read(authNotifierProvider.notifier)
              .logout(unregisterDevice: false);
        },
      );
      if (mounted) _syncAuth(ref.read(authNotifierProvider));
    });
  }

  void _syncAuth(AuthState auth) {
    final runtime = ref.read(notificationRuntimeProvider);
    if (auth.status == AuthStatus.authenticated && auth.role == 'WORKER') {
      runtime.activate();
    } else if (auth.status == AuthStatus.unauthenticated) {
      runtime.deactivate();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationRuntimeProvider).onResume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authNotifierProvider, (_, next) => _syncAuth(next));
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'WorkFloow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }
}
