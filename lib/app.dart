import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'core/widgets.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'state/app_state.dart';

class SistersApp extends StatelessWidget {
  final AppState state;

  const SistersApp({Key? key, required this.state}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'SisterSOS',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.initialized || state.isRestoringSession) return const _LoadingScreen();
    if (state.profile == null) return const WelcomeScreen();
    return const MainShell();
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LogoMark(size: 68),
              const SizedBox(height: 18),
              Text(
                'Sister',
                style: appText(size: 24, weight: FontWeight.w800, letterSpacing: -0.5),
              ),
              const SizedBox(height: 20),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.coralBright),
              ),
              const SizedBox(height: 14),
              Text(
                'Signing in to your safety network…',
                style: appText(size: 12.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
