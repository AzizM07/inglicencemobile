import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

// IDs et init LevelPlay : définis dans l'écran de test (inchangé).
import '../screens/levelplay_test_screen.dart'
    show LevelPlayIds, LevelPlayService;
import 'stats_service.dart';

/// ═══════════════════════════════════════════════════════════════════════
///  INTERRUPTEUR DE LA PUB PLEIN ÉCRAN (interstitiel + « Pub dans 3 »)
/// ═══════════════════════════════════════════════════════════════════════
/// false : bloquée. Rien n'est chargé, compté ni affiché ; le code reste là.
/// true  : revient comme avant (4 actions ou 3 fiches, 60 s minimum entre deux).
const bool kInterstitielActif = false;

/// ═══════════════════════════════════════════════════════════════════════
///  PUBS — Meta Audience Network via Unity LevelPlay (AdMob supprimé).
/// ═══════════════════════════════════════════════════════════════════════
///
/// Les IDs des blocs sont dans LevelPlayIds (levelplay_test_screen.dart).
/// Les écrans utilisent uniquement :
///  • PersistentBannerHost → bannière unique de l'app (widgets/persistent_banner_ad.dart)
///  • InterstitialAdService (ci-dessous), bloqué par kInterstitielActif
class AdIds {
  /// Nom du placement « Native » créé dans LevelPlay (Setup → Placements)
  /// pour IngLicence. Laisse vide pour utiliser le placement par défaut.
  /// Si aucun natif ne s'affiche, crée un placement Native dans LevelPlay et
  /// écris son nom ici.
  static const String nativePlacement = '';

  /// Ancien nom AdMob, gardé pour que les écrans compilent sans changement
  /// (NativeAdManager ignore cette valeur).
  static String get native => '';

  static String get banner => LevelPlayIds.banner;
  static String get interstitial => LevelPlayIds.interstitial;
  static String get rewarded => LevelPlayIds.rewarded;

  /// false = pas d'ID de bannière pour cette plateforme (iOS tant que le bloc
  /// n'est pas créé) : aucune pub n'est demandée, l'app marche normalement.
  /// La bannière est le seul format utilisé ; l'interstitiel vérifie son propre
  /// ID dans InterstitialAdService.
  static bool get enabled => LevelPlayIds.banner.isNotEmpty;
}

// ═══════════════════════════════════════════════════════════════════════
//  LOGS PUBS — visibles dans le terminal de `flutter run` (aussi en release)
// ═══════════════════════════════════════════════════════════════════════
// Toutes les lignes commencent par [ADS] : facile à repérer.

String _statsAdKind(String where) {
  final w = where.toLowerCase();
  if (w.contains('banni')) return 'banner';
  if (w.contains('natif')) return 'native';
  if (w.contains('interstit')) return 'interstitial';
  if (w.contains('r\u00e9comp') || w.contains('recomp')) return 'rewarded';
  return 'other';
}

void logAdLoaded(String where, {String? host, Map<String, dynamic>? extra}) {
  debugPrint('[ADS] ✅ $where chargée');
  StatsService.ad('loaded', _statsAdKind(where), host: host, extra: extra); // STATS_V1
}

/// Réseau qui fournit la pub (Meta, Unity Ads…). Lecture prudente : si le SDK
/// change de forme, on perd seulement cette information, jamais la pub.
Map<String, dynamic> adDetails(LevelPlayAdInfo info) {
  try {
    final dynamic d = info;
    final net = '${d.adNetwork ?? ''}';
    if (net.isNotEmpty) return {'net': net};
  } catch (_) {}
  return {};
}

void logAdError(String where, Object error, {String? host, Map<String, dynamic>? extra}) {
  debugPrint('[ADS] ❌ $where échec : $error');
  StatsService.ad('failed', _statsAdKind(where), error: error, host: host, extra: extra); // STATS_V1
}

/// Service interstitiel avec DEUX déclencheurs indépendants, un même pool
/// d'annonce et un même cap de temps :
///
///  • [registerEcoleOpen] — déclencheur PRINCIPAL : une pub toutes les
///    [_everyEcole] ouvertures de fiche école (point de rupture naturel, peu
///    gênant). À appeler AU RETOUR d'une fiche.
///  • [registerAction] — actions générales (ex. « Calculer le Score A ») :
///    une pub toutes les [_every].
///
/// Cap de temps [_cooldown] GLOBAL : jamais deux plein-écran à moins de 60 s.
///
/// AVERTISSEMENT « Pub dans 3 » : avant chaque interstitiel, une pilule
/// navy avec compte à rebours (AdIncomingPill) s'affiche 3 s, PUIS la pub
/// s'ouvre. Elle n'apparaît QUE si la pub est déjà chargée.
///
/// RECHARGEMENT après échec : délai PROGRESSIF (30 s, 60 s, 120 s, 240 s,
/// puis 5 min max).
class InterstitialAdService {
  /// Pub plein écran autorisée ET bloc créé pour cette plateforme.
  static bool get _enabled =>
      kInterstitielActif && AdIds.interstitial.isNotEmpty;

  static LevelPlayInterstitialAd? _ad;
  static bool _ready = false;
  static bool _loading = false;

  // Retry progressif après échec de chargement.
  static int _failures = 0;
  static Timer? _retryTimer;
  static const int _retryBaseSeconds = 30;
  static const int _retryMaxSeconds = 300;

  // Compteur "actions générales" (ex. clic sur « Calculer le Score A »).
  static int _actions = 0;
  static const int _every = 4;

  // Compteur DÉDIÉ aux ouvertures de fiche école (déclencheur principal).
  static int _ecoleOpens = 0;
  static const int _everyEcole = 3; // une pub toutes les 3 fiches ouvertes

  // Cap de temps global entre deux interstitiels.
  static const Duration _cooldown = Duration(seconds: 60);
  static DateTime? _lastShown;

  // true pendant le compte à rebours + la pub : évite un double déclenchement.
  static bool _showing = false;

  static Future<void> load() async {
    if (!_enabled || _loading || _ready) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _loading = true;
    final bool ok = await LevelPlayService.instance.ensureInit();
    if (!ok) {
      _loading = false;
      _failures++;
      logAdError('Interstitiel', 'init LevelPlay');
      _scheduleRetry();
      return;
    }
    _ad ??= LevelPlayInterstitialAd(adUnitId: AdIds.interstitial)
      ..setListener(_InterstitialListener());
    StatsService.ad('request', 'interstitial'); // STATS_V1
    _ad!.loadAd();
  }

  static void _onLoaded() {
    _loading = false;
    _ready = true;
    _failures = 0;
    logAdLoaded('Interstitiel');
  }

  static void _onLoadFailed(Object error) {
    _loading = false;
    _ready = false;
    _failures++;
    logAdError('Interstitiel', error);
    _scheduleRetry();
  }

  static void _onClosedOrFailedToShow() {
    _showing = false;
    _ready = false;
    load(); // précharge la prochaine
  }

  /// Programme UN nouvel essai après un délai qui double à chaque échec.
  static void _scheduleRetry() {
    final int seconds = math.min(
      _retryMaxSeconds,
      _retryBaseSeconds * (1 << math.min(_failures - 1, 4)),
    );
    debugPrint('[ADS] ⏳ Interstitiel : nouvel essai dans $seconds s '
        '(échec n°$_failures)');
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: seconds), load);
  }

  /// Ouverture de fiche école (à appeler AU RETOUR de la fiche).
  static void registerEcoleOpen() {
    if (!_enabled) return;
    _ecoleOpens++;
    if (_ecoleOpens < _everyEcole) return;
    if (_tryShow()) _ecoleOpens = 0;
  }

  /// Action générale significative (ex. « Calculer le Score A »).
  static void registerAction() {
    if (!_enabled) return;
    _actions++;
    if (_actions < _every) return;
    if (_tryShow()) _actions = 0;
  }

  /// Tente d'afficher l'interstitiel. Retourne true UNIQUEMENT si la pub va
  /// réellement s'afficher (→ l'appelant remet alors son compteur à zéro).
  static bool _tryShow() {
    if (!_enabled) return false;
    if (_showing) return false;

    final last = _lastShown;
    if (last != null && DateTime.now().difference(last) < _cooldown) {
      return false;
    }

    final ad = _ad;
    if (ad == null || !_ready) {
      if (_retryTimer == null) load();
      return false;
    }

    // La pub est prête -> on la réserve, puis avertissement 3 s, puis pub.
    _ready = false;
    _showing = true;
    _lastShown = DateTime.now();
    AdIncomingPill.show(onDone: () {
      try {
        ad.showAd(placementName: 'Default');
      } catch (e) {
        debugPrint('[ADS] ❌ Interstitiel : échec d\'affichage $e');
        _onClosedOrFailedToShow();
      }
    });
    return true;
  }
}

class _InterstitialListener with LevelPlayInterstitialAdListener {
  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => InterstitialAdService._onLoaded();

  @override
  void onAdLoadFailed(LevelPlayAdError error) =>
      InterstitialAdService._onLoadFailed(error);

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'interstitial'); // STATS_V1

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    logAdError('Interstitiel (affichage)', error);
    InterstitialAdService._onClosedOrFailedToShow();
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'interstitial'); // STATS_V1

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) =>
      InterstitialAdService._onClosedOrFailedToShow();

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}
}

// ═══════════════════════════════════════════════════════════════════════
//  AVERTISSEMENT « PUB DANS 3 » — pilule compacte avec compte à rebours
// ═══════════════════════════════════════════════════════════════════════

/// Clé du Navigator racine : permet d'afficher la pilule par-dessus
/// N'IMPORTE QUEL écran, sans BuildContext. À brancher dans main.dart :
///   MaterialApp(navigatorKey: AdOverlay.navigatorKey, ...)
class AdOverlay {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
}

/// Pilule navy centrée en bas : [icône]  Pub dans  (3)
/// L'anneau corail se vide en [duration], puis la pilule disparaît et
/// [onDone] lance l'interstitiel. Ne bloque aucun toucher (IgnorePointer).
class AdIncomingPill extends StatefulWidget {
  const AdIncomingPill({super.key, required this.duration, required this.onFinished});

  final Duration duration;
  final VoidCallback onFinished;

  static const Color _navy = Color(0xFF14183A);
  static const Color _track = Color(0xFF2B3790);
  static const Color _coral = Color(0xFFFF6B5B);
  static const Color _coralSoft = Color(0xFFFF8A7D);

  /// Affiche la pilule puis appelle [onDone]. Sans Overlay disponible,
  /// la pub est lancée directement (comportement d'avant).
  static void show({
    required VoidCallback onDone,
    Duration duration = const Duration(seconds: 3),
  }) {
    final overlay = AdOverlay.navigatorKey.currentState?.overlay;
    if (overlay == null) {
      onDone();
      return;
    }
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => AdIncomingPill(
        duration: duration,
        onFinished: () {
          entry.remove();
          onDone();
        },
      ),
    );
    overlay.insert(entry);
  }

  @override
  State<AdIncomingPill> createState() => _AdIncomingPillState();
}

class _AdIncomingPillState extends State<AdIncomingPill>
    with TickerProviderStateMixin {
  // Apparition / disparition (glisse + fondu).
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 200),
  );
  // Compte à rebours (0 -> 1).
  late final AnimationController _count =
      AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    _enter.forward();
    _count.forward().whenComplete(() async {
      if (!mounted) return;
      await _enter.reverse();
      widget.onFinished();
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Au-dessus de la navbar (~91 px) + zone système (Android / iPhone).
    final double bottom = MediaQuery.paddingOf(context).bottom + 104;
    final curved = CurvedAnimation(
      parent: _enter,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeIn,
    );

    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _enter,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.8), end: Offset.zero)
                  .animate(curved),
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  liveRegion: true,
                  label: 'Une publicité va s\'afficher dans quelques secondes',
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
                    decoration: BoxDecoration(
                      color: AdIncomingPill._navy,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.campaign_rounded,
                            size: 18, color: AdIncomingPill._coralSoft),
                        const SizedBox(width: 8),
                        const Text(
                          'Pub dans',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Anneau + chiffre
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: AnimatedBuilder(
                            animation: _count,
                            builder: (context, _) {
                              final double t = _count.value;
                              final int secs = math.max(
                                  1,
                                  (widget.duration.inMilliseconds *
                                          (1 - t) /
                                          1000)
                                      .ceil());
                              return CustomPaint(
                                painter: _RingPainter(
                                  progress: 1 - t,
                                  track: AdIncomingPill._track,
                                  color: AdIncomingPill._coral,
                                ),
                                child: Center(
                                  child: Text(
                                    '$secs',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Anneau de progression : piste + arc restant (part du haut, sens horaire).
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  });

  final double progress; // 1 = plein, 0 = vide
  final Color track, color;

  @override
  void paint(Canvas canvas, Size size) {
    const double stroke = 3;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    canvas.drawArc(
      arcRect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress;
}