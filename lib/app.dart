import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/auth/auth_state.dart';
import 'providers/auth/auth_notifier.dart';
import 'routes/app_router.dart';
import 'services/auth/session_guard.dart';
import 'services/notification/notification_navigation.dart';
import 'services/notification/notification_runtime.dart';
import 'theme/app_theme.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});
  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  bool _ready = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final runtime = ref.read(notificationRuntimeProvider);
      await runtime.configure(
        canBufferTap: () =>
            mounted && ref.read(authNotifierProvider.notifier).canRestoreTap,
        onOpen: (notification, snapshot, valid) async {
          if (!mounted || !valid()) return;
          await WorkerNotificationNavigation.open(
            router: ref.read(routerProvider),
            notification: notification,
            ref: ref,
            expectedSession: snapshot,
            stillValid: valid,
          );
        },
      );
      if (!mounted) return;
      _ready = true;
      _syncAuth(ref.read(authNotifierProvider));
    });
  }

  void _syncAuth(AuthState auth) {
    // AuthNotifier alone owns destructive cleanup. An app listener must never
    // queue a second deleteToken against a later account.
    if (_ready &&
        auth.status == AuthStatus.authenticated &&
        auth.role == 'WORKER') {
      ref.read(notificationRuntimeProvider).activate();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(authNotifierProvider.notifier).onResume());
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
    final epoch = ref.watch(accountEpochProvider);
    final router = ref.watch(routerProvider);
    // Drops every route, modal, ScaffoldMessenger and local widget cache on
    // generation change, including attachment and form detail views.
    return MaterialApp.router(
      key: ValueKey(epoch),
      title: 'WorkFloow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }
}
