// first_launch.dart — FIRST_LAUNCH_V1
//
// Premier lancement : l'accueil (RootShell) est construit DERRIÈRE l'écran de
// bienvenue. Les pubs natives de l'accueil commencent donc à charger dès la
// première page de bienvenue (LevelPlay a besoin que la vue existe).
//
// Tant que [FirstLaunch.onboarding] vaut true :
//   • l'accueil ne reçoit ni toucher ni bouton retour ;
//   • les pubs natives restent FERMÉES (0 px) même si elles sont chargées :
//     elles ne s'ouvrent qu'une fois l'accueil réellement visible
//     (pas de pub affichée en cachette derrière un écran).

import 'package:flutter/material.dart';

import '../screens/onboarding_screen.dart';
import 'stats_service.dart';

class FirstLaunch {
  FirstLaunch._();

  /// true pendant que l'écran de bienvenue couvre l'accueil.
  static final ValueNotifier<bool> onboarding = ValueNotifier<bool>(false);
}

/// Place [child] (l'app) sous l'écran de bienvenue au premier lancement.
/// L'app garde la même place dans l'arbre : rien n'est reconstruit à la fin
/// de la bienvenue, la pub déjà chargée reste là.
class FirstLaunchHost extends StatefulWidget {
  const FirstLaunchHost({
    super.key,
    required this.showOnboarding,
    required this.child,
  });

  final bool showOnboarding;
  final Widget child;

  @override
  State<FirstLaunchHost> createState() => _FirstLaunchHostState();
}

class _FirstLaunchHostState extends State<FirstLaunchHost> {
  late bool _mounted = widget.showOnboarding; // overlay présent dans l'arbre
  bool _fading = false;

  @override
  void initState() {
    super.initState();
    FirstLaunch.onboarding.value = widget.showOnboarding;
  }

  void _done() {
    if (_fading) return;
    FirstLaunch.onboarding.value = false; // les pubs de l'accueil peuvent s'ouvrir
    StatsService.page('app:/home');
    setState(() => _fading = true);
  }

  @override
  Widget build(BuildContext context) {
    final bool covered = _mounted && !_fading;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Toujours le 1er enfant : l'app n'est jamais reconstruite.
        IgnorePointer(
          ignoring: covered,
          child: ExcludeSemantics(excluding: covered, child: widget.child),
        ),
        if (_mounted)
          IgnorePointer(
            ignoring: _fading,
            child: AnimatedOpacity(
              opacity: _fading ? 0 : 1,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOut,
              onEnd: () {
                if (_fading && mounted) setState(() => _mounted = false);
              },
              child: OnboardingScreen(onTermine: _done),
            ),
          ),
      ],
    );
  }
}
