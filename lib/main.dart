import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/score_a_screen.dart';
import 'screens/score_e_screen.dart';
import 'services/ad_service.dart';
import 'widgets/native_ad_preload.dart';
import 'widgets/persistent_banner_ad.dart';
import 'services/notification_service.dart';
import 'services/update_service.dart';
import 'screens/onboarding_screen.dart';
import 'services/first_launch.dart'; // FIRST_LAUNCH_V1
import 'screens/levelplay_test_screen.dart';
import 'services/score_a_store.dart';
import 'services/licence_store.dart';
import 'package:flutter/services.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'services/stats_service.dart';
import 'services/version_gate.dart';

// ─────────────────────────────────────────────────────────────────────────
//  MODE TEST ADMOB  ⚠️ REMETTRE À false AVANT TOUTE RELEASE PLAY STORE
// ─────────────────────────────────────────────────────────────────────────
// true  -> ton téléphone est déclaré « appareil de test » AdMob
//          + appui long sur la bulle corail de la barre du bas = ouverture
//          de l'écran de TEST LEVELPLAY (bannière, interstitiel, récompensée,
//          journal des événements).
// false -> comportement normal de production (aucun accès à l'écran de test).
const bool kAdsTestMode = false;

/// IDs d'appareil de test (relevés dans le logcat :
/// « Use RequestConfiguration.Builder().setTestDeviceIds(...) »).
/// L'ID change selon l'installation (Play Store vs flutter run) : on garde
/// les deux. Si le logcat affiche encore ce message avec un AUTRE ID,
/// ajoute-le ici.
const List<String> kAdsTestDeviceIds = [
  '07E6E9323BEE41BC4286575C9F1E1022', // version Play Store
  'AE0785F9369012E9868453E16BEB2CAF', // version locale (flutter run --release)
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  StatsService.catchErrors(); // PUBS_V1 : les bugs arrivent dans l'admin

  // NATIVE_PRELOAD_V4 : pubs Meta via LevelPlay, lancées EN PREMIER (sans attendre
  // Firebase ni la permission des notifications) + réserve de natifs préchargés.
  if (AdIds.enabled) {
    LevelPlayService.instance.ensureInit();
    NativePreloader.instance.configure(
      placement: AdIds.nativePlacement,
      ensureInit: LevelPlayService.instance.ensureInit,
    );
    NativePreloader.instance.warmUp();
  }

  await ScoreAStore.init(); // recharge le Score A enregistré (session précédente)
  await LicenceStore.init(); // recharge la Licence enregistrée (affichée sur l'accueil)

  // Barre système Android (boutons / gestes) : l'app dessine dessous et elle
  // est transparente -> c'est notre barre de navigation blanche qui apparaît
  // derrière les boutons (plus de bande sombre sous la navbar).
  // iOS n'a pas de barre de navigation système : réglage Android uniquement.
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark, // icônes sombres sur blanc
      systemNavigationBarContrastEnforced: false,
    ));
  }

  StatsService.init(); // STATS_V1 (sans await : ne bloque pas le démarrage)
  // PERSISTENT_BANNER_V1 : le plein écran se précharge APRÈS la bannière.
  PersistentBannerHost.firstResult.then((_) => InterstitialAdService.load());
  await VersionGate.init(); // GATE_V1 (blocage des anciennes versions)
  final bool onboardingVu = await OnboardingScreen.aEteVu();

  // Connu avant la 1re image : pas de pub pendant la bienvenue.
  FirstLaunch.onboarding.value = !onboardingVu;

  runApp(IngLicenceApp(afficherOnboarding: !onboardingVu));
}

/// Firebase + notifications push. Lancé APRÈS le premier écran : la demande de
/// permission et l'abonnement réseau ne retardent plus l'app ni les pubs.
/// Si la config Firebase manque, l'app marche simplement sans notifications.
Future<void> _initPush() async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    await NotificationService.init();
  } catch (e) {
    debugPrint('Firebase / notifications désactivés : $e');
  }
}

class IngLicenceApp extends StatefulWidget {
  final bool afficherOnboarding;
  const IngLicenceApp({super.key, required this.afficherOnboarding});

  @override
  State<IngLicenceApp> createState() => _IngLicenceAppState();
}

class _IngLicenceAppState extends State<IngLicenceApp> {
  late bool _afficherOnboarding = widget.afficherOnboarding;

  @override
  void initState() {
    super.initState();
    // iOS : fenêtre Apple « Autoriser le suivi ? » (App Tracking Transparency).
    // Elle doit s'afficher quand l'app est déjà visible, d'où le post-frame
    // + petit délai. Sans réponse « Autoriser », AdMob sert des pubs non
    // personnalisées (l'app marche quand même).
    // Les notifications viennent après : une seule fenêtre système à la fois.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Platform.isIOS) {
        await Future.delayed(const Duration(milliseconds: 600));
        try {
          var status = await AppTrackingTransparency.trackingAuthorizationStatus;
          if (status == TrackingStatus.notDetermined) {
            status = await AppTrackingTransparency.requestTrackingAuthorization();
          }
          StatsService.act('att', label: status.name); // PUBS_V1
        } catch (e) {
          debugPrint('ATT indisponible : $e');
        }
        LevelPlayService.instance.trackingAnswered(); // les pubs peuvent démarrer
      }
      await _initPush();
    });

    // Mise à jour flexible (Android + iOS) : quelques secondes après
    // l'ouverture, pour ne pas se superposer à la fenêtre de suivi (iOS)
    // ni à l'onboarding.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(seconds: 4));
      await UpdateService.check();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Permet à AdIncomingPill (« Pub dans 3 ») de s'afficher par-dessus
      // n'importe quel écran avant un interstitiel.
      navigatorKey: AdOverlay.navigatorKey,
      navigatorObservers: [StatsRouteObserver()], // STATS_V1
      // PERSISTENT_BANNER_V1 : une seule bannière, qui glisse d'une page à l'autre.
      builder: (context, child) => PersistentBannerHost(
        child: VersionGate.wrap(StatsTapCapture(child: child ?? const SizedBox.shrink())), // STATS_V1 GATE_V1
      ),
      // Permet à UpdateService d'afficher le bandeau « nouvelle version ».
      scaffoldMessengerKey: UpdateService.messengerKey,
      title: 'Ing-Licence',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // 👇 setState direct au lieu de Navigator.of(context). L'ancien code
      // utilisait le context de IngLicenceApp.build, qui est AU-DESSUS du
      // Navigator créé en interne par MaterialApp — Navigator.of(context)
      // ne le trouvait donc pas et l'appel échouait silencieusement.
      // FIRST_LAUNCH_V1 : au 1er lancement l'accueil est construit SOUS la bienvenue
      // (sa pub charge pendant ce temps et s'ouvre quand l'accueil devient visible).
      home: FirstLaunchHost(
        showOnboarding: _afficherOnboarding,
        child: const RootShell(),
      ),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  DateTime? _lastBack;

  void _go(int i) {
    if (i != _index) StatsService.tab(i); // STATS_V1
    setState(() => _index = i);
  }

  void _onBack() {
    if (FirstLaunch.onboarding.value) return; // FIRST_LAUNCH_V1
    // Score A / Score E -> retour à l'Accueil.
    if (_index != 0) {
      _go(0);
      return;
    }
    // Accueil -> double retour pour quitter (Android uniquement :
    // Apple interdit aux apps de se fermer elles-mêmes).
    if (!Platform.isAndroid) return;
    final now = DateTime.now();
    final last = _lastBack;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Appuyez encore une fois pour quitter'),
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    // Blog volontairement retiré de la version mobile.
    final pages = [
      HomeScreen(onNavigate: _go, active: _index == 0),
      ScoreAScreen(active: _index == 1),
      ScoreEScreen(active: _index == 2),
    ];

    return PopScope(
      canPop: false, // on gère le retour nous-mêmes
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBack();
      },
      child: Scaffold(
        // Le corps passe SOUS la barre : l'encoche et les côtés laissent voir
        // le vrai fond de la page (plus de bande vide au-dessus de la barre).
        // Flutter ajoute automatiquement la hauteur de la barre au padding
        // bas (MediaQuery) : les SafeArea des écrans évitent qu'elle cache
        // le contenu.
        extendBody: true,
        body: IndexedStack(
          sizing: StackFit.expand,
          index: _index,
          children: pages,
        ),
        // Barre de navigation « pilule flottante » (voir _PillNavBar plus bas).
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PillNavBar(
              index: _index,
              onTap: _go,
              items: const [
                _NavItem('Accueil'),
                _NavItem('Score A'),
                _NavItem('Score E'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────
//  BARRE DE NAVIGATION « PILULE FLOTTANTE »  (NAV_PILL_V1)
// ─────────────────────────────────────────────────────────────────────────
//
// Carte blanche arrondie qui flotte au-dessus du contenu ; l'onglet actif est
// une pilule bleue (bleu de l'accueil) qui glisse d'un onglet à l'autre.
// Le corps de l'écran passe sous la barre (extendBody) : sa hauteur totale
// (marges + zone système) est ajoutée automatiquement au padding bas.
// Mode test (kAdsTestMode) : appui long sur l'onglet actif = écran de test pubs.

const Color _kNavActive = Color(0xFF6F86FF);
const Color _kNavInactive = Color(0xFF8A90AD);

class _NavItem {
  const _NavItem(this.label);
  final String label;
}

class _PillNavBar extends StatelessWidget {
  const _PillNavBar({
    required this.index,
    required this.onTap,
    required this.items,
  });

  final int index;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  static const double _barH = 60;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 6, 14, 12 + bottomInset),
      child: Container(
        height: _barH,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_barH / 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2420234A),
              blurRadius: 26,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final double itemW = c.maxWidth / items.length;
            return Stack(
              children: [
                // Pilule bleue : glisse sous l'onglet actif.
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  left: index * itemW + 8,
                  top: 8,
                  width: itemW - 16,
                  height: _barH - 16,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _kNavActive,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x666F86FF),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (int i = 0; i < items.length; i++)
                      Expanded(
                        child: _PillNavButton(
                          label: items[i].label,
                          selected: i == index,
                          onTap: () => onTap(i),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PillNavButton extends StatelessWidget {
  const _PillNavButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TextStyle base =
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // Mode test uniquement : appui long sur l'onglet actif = écran de test LevelPlay.
        onLongPress: (selected && kAdsTestMode)
            ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'app:/test-pubs'),
                    builder: (_) => const LevelPlayTestScreen(),
                  ),
                )
            : null,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: base.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : _kNavInactive,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}
