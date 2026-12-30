// persistent_banner_ad.dart — UNE seule bannière 320x50 qui glisse d'une page
// à l'autre.
//
// PERSISTENT_BANNER_V3
//
// PRINCIPE
//   • PersistentBannerHost (dans MaterialApp.builder) porte la seule vue pub,
//     posée AU-DESSUS du Navigator. Elle est créée une fois et n'est jamais
//     détruite : changer de page ne la recharge pas.
//   • Chaque page contient un BannerSlot : un espace vide réservé, à l'endroit
//     où la pub doit se poser. L'hôte suit l'emplacement de la page affichée
//     et y fait glisser la pub.
//   • L'espace est réservé dès l'ouverture de la page : quand la pub arrive,
//     aucun bouton ne bouge.
//
// Pendant le glissement elle n'est pas cliquable (pas de clic par erreur).
//
// Elle se cache (sans être détruite) quand une fenêtre, une feuille ou un menu
// est ouvert, sur une page sans BannerSlot, pendant la bienvenue et sur
// l'écran bloquant de VersionGate.
//
// Sans identifiants de pub (iOS pour l'instant) : les BannerSlot font 0 px.
//
// En cas d'échec : nouvel essai après 5, 10, 20, 40 puis 60 s, et tout de
// suite quand l'utilisateur revient dans l'app.
//
// Logs : [ADS-T] bannière unique …

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../screens/levelplay_test_screen.dart' show LevelPlayService;
import '../services/ad_service.dart';
import '../services/first_launch.dart';
import '../services/stats_service.dart';
import '../services/version_gate.dart';

/// false : LevelPlay remplace l'annonce sur place, au rythme réglé dans le
///         tableau de bord (la bannière ne disparaît jamais).
/// true  : la même annonce reste affichée jusqu'à la fermeture de l'app
///         (une seule impression par ouverture, donc moins de revenus).
const bool kBanniereFigee = false;

/// Carte blanche autour de la pub. La marge de 4 px évite que les coins
/// arrondis coupent l'annonce (et l'icône AdChoices de Meta).
const double _kCardPad = 4;
const double _kCardHeight = 50 + 2 * _kCardPad;

/// Espace réservé à la bannière dans une page. À placer dans une zone FIXE
/// (pas dans une liste qui défile).
class BannerSlot extends StatefulWidget {
  const BannerSlot({
    super.key,
    this.active = true,
    this.above = 12,
    this.below = 4,
  });

  /// Pour les onglets : false quand l'onglet n'est pas affiché.
  final bool active;

  /// Espace entre ce qui précède et la pub, puis entre la pub et la suite.
  /// [above] négatif : la pub déborde sur ce qui précède (accueil).
  final double above, below;

  @override
  State<BannerSlot> createState() => _BannerSlotState();
}

class _BannerSlotState extends State<BannerSlot> {
  static final List<_BannerSlotState> _all = [];

  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _all.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _all.remove(this);
    super.dispose();
  }

  /// Haut de la pub pour la page affichée, ou null s'il n'y a pas de place.
  static double? currentTop() {
    for (final slot in _all.reversed) {
      final double? top = slot._top();
      if (top != null) return top;
    }
    return null;
  }

  double? _top() {
    final route = _route;
    // isCurrent est faux dès qu'une fenêtre ou une autre page est au-dessus.
    if (!mounted || !widget.active || route == null || !route.isCurrent) {
      return null;
    }
    final RenderObject? box = context.findRenderObject();
    final RenderObject? page = route.subtreeContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || page == null) {
      return null;
    }
    // Position dans la page elle-même : l'animation d'ouverture de la page
    // n'est pas comptée, la pub va donc droit à sa place finale.
    return box.localToGlobal(Offset(0, widget.above), ancestor: page).dy;
  }

  @override
  Widget build(BuildContext context) {
    if (!AdIds.enabled) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      height: widget.above + _kCardHeight + widget.below,
    );
  }
}

class PersistentBannerHost extends StatefulWidget {
  const PersistentBannerHost({super.key, required this.child});

  final Widget child;

  static final Completer<void> _first = Completer<void>();

  /// Terminé dès la première réponse de la bannière (pub ou échec), au plus
  /// tard après 6 s. Sert à laisser le réseau à la bannière au démarrage.
  static Future<void> get firstResult => _first.future
      .timeout(const Duration(seconds: 6), onTimeout: () {});

  @override
  State<PersistentBannerHost> createState() => _PersistentBannerHostState();
}

class _PersistentBannerHostState extends State<PersistentBannerHost>
    with WidgetsBindingObserver {
  static const List<int> _retrySeconds = [5, 10, 20, 40, 60];

  final GlobalKey<LevelPlayBannerAdViewState> _key =
      GlobalKey<LevelPlayBannerAdViewState>();
  late final _BannerListener _listener =
      _BannerListener(
    onLoaded: _onLoaded,
    onFailed: _onFailed,
    isVisible: () => _visible,
  );

  final Stopwatch _sw = Stopwatch()..start();
  Timer? _retryTimer;
  int _failures = 0;
  bool _sdkReady = false;
  bool _viewCreated = false; // la vue native existe : loadAd() est possible
  bool _mountView = false; // passe à true une fois, puis ne change plus
  bool _loaded = false;
  double _top = 0; // position de la pub à l'écran
  bool _hasPlace = false; // la page affichée a un BannerSlot
  bool _moving = false; // en train de glisser : non cliquable
  Timer? _moveTimer;
  bool _paused = false; // rafraîchissement LevelPlay en pause

  // PUBS_V1 : temps réel passé avec la bannière à l'écran, page par page.
  final Stopwatch _loadSw = Stopwatch();
  Timer? _seenTimer;
  String _seenScreen = '';
  int _seenSecs = 0;

  /// La bannière est vraiment à l'écran (chargée, avec sa place, rien dessus).
  bool get _visible => _loaded && _hasPlace && !_covered;

  void _countSeen() {
    final String page = StatsService.screen;
    if (page != _seenScreen) {
      _sendSeen();
      _seenScreen = page;
    }
    if (_visible && StatsService.inForeground) _seenSecs++;
    // Reste longtemps sur la même page : envoi régulier, rien n'est perdu.
    if (_seenSecs >= 60) _sendSeen();
  }

  void _sendSeen() {
    if (_seenSecs > 0) {
      StatsService.ad('seen', 'banner',
          host: _seenScreen, on: true, extra: {'s': _seenSecs});
    }
    _seenSecs = 0;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FirstLaunch.onboarding.addListener(_onContextChanged);
    VersionGate.state.addListener(_onContextChanged);
    if (AdIds.enabled) {
      _initSdk();
      _watchSlot();
      _seenTimer = Timer.periodic(const Duration(seconds: 1), (_) => _countSeen());
      StatsService.onLeave = _sendSeen;
    }
  }

  /// Après chaque image dessinée (sans en provoquer), relit la place de la pub.
  void _watchSlot() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final double? top = _BannerSlotState.currentTop();
      final bool hasPlace = top != null;
      if (hasPlace != _hasPlace || (top != null && (top - _top).abs() > 0.5)) {
        setState(() {
          _hasPlace = hasPlace;
          if (top != null) {
            _top = top; // sans place : on garde la dernière position
            _moving = true;
          }
        });
        if (top != null) {
          _moveTimer?.cancel();
          _moveTimer = Timer(const Duration(milliseconds: 600), () {
            if (mounted) setState(() => _moving = false);
          });
        }
      }
      _watchSlot();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FirstLaunch.onboarding.removeListener(_onContextChanged);
    VersionGate.state.removeListener(_onContextChanged);
    _retryTimer?.cancel();
    _moveTimer?.cancel();
    _seenTimer?.cancel();
    try {
      _key.currentState?.destroy();
    } catch (_) {}
    super.dispose();
  }

  bool get _covered {
    final st = VersionGate.state.value.status;
    return FirstLaunch.onboarding.value ||
        st == GateStatus.force ||
        st == GateStatus.maintenance;
  }

  Future<void> _initSdk() async {
    final bool ok = await LevelPlayService.instance.ensureInit();
    if (!mounted) return;
    if (!ok) {
      _onFailed('init LevelPlay');
      return;
    }
    debugPrint('[ADS-T] bannière unique : SDK prêt après ${_sw.elapsedMilliseconds} ms');
    _sdkReady = true;
    _onContextChanged();
  }

  /// Bienvenue terminée, blocage levé, SDK prêt… : on réévalue l'affichage.
  /// Peut être appelé pendant un build (FirstLaunchHost) : on attend la fin.
  void _onContextChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        // Pas de pub chargée en cachette derrière la bienvenue ou un blocage.
        if (_sdkReady && !_covered) _mountView = true;
      });
      _applyRefresh();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _applyRefresh() {
    if (!_loaded) return;
    final bool pause = kBanniereFigee || _covered;
    if (pause == _paused) return;
    _paused = pause;
    if (pause) {
      _key.currentState?.pauseAutoRefresh();
    } else {
      _key.currentState?.resumeAutoRefresh();
    }
  }

  void _load() {
    if (!mounted || _loaded) return;
    if (!_sdkReady) {
      _initSdk();
      return;
    }
    final view = _key.currentState;
    if (!_viewCreated || view == null) return;
    _loadSw
      ..reset()
      ..start();
    StatsService.ad('request', 'banner', extra: {'try': _failures + 1});
    view.loadAd();
  }

  void _onLoaded(LevelPlayAdInfo info) {
    // 1re pub : temps de chargement. Ensuite LevelPlay la remplace tout seul.
    logAdLoaded('Bannière', extra: {
      ...adDetails(info),
      if (_loaded) 'auto': 1 else 'ms': _loadSw.elapsedMilliseconds,
    });
    _retryTimer?.cancel();
    _failures = 0;
    if (!PersistentBannerHost._first.isCompleted) {
      PersistentBannerHost._first.complete();
    }
    if (!mounted || _loaded) return; // annonce remplacée sur place : rien à faire
    debugPrint('[ADS-T] bannière unique chargée : ${_sw.elapsedMilliseconds} ms après le premier écran');
    setState(() => _loaded = true);
    _applyRefresh();
  }

  void _onFailed(Object error) {
    logAdError('Bannière', error, extra: {if (_loaded) 'auto': 1});
    if (!PersistentBannerHost._first.isCompleted) {
      PersistentBannerHost._first.complete();
    }
    if (!mounted || _loaded) return; // l'annonce déjà affichée reste en place
    final int s =
        _retrySeconds[math.min(_failures, _retrySeconds.length - 1)];
    _failures++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: s), _load);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Un essai était en attente (réseau coupé…) : on le lance tout de suite.
    if (state == AppLifecycleState.resumed &&
        !_loaded &&
        (_retryTimer?.isActive ?? false)) {
      _retryTimer?.cancel();
      _failures = 0;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final double adW = LevelPlayAdSize.BANNER.width.toDouble();
    final double adH = LevelPlayAdSize.BANNER.height.toDouble();
    // Très petits écrans (320 px de large) : pas de marge sur les côtés.
    final double side = ((MediaQuery.sizeOf(context).width - adW) / 2)
        .clamp(0.0, _kCardPad)
        .toDouble();
    final bool visible = _visible;

    final Widget card = Container(
      width: adW + 2 * side,
      height: _kCardHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x2620234A), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: SizedBox(
        width: adW,
        height: adH,
        child: _mountView
            ? LevelPlayBannerAdView(
                key: _key,
                adUnitId: AdIds.banner,
                adSize: LevelPlayAdSize.BANNER,
                listener: _listener,
                placementName: 'DefaultBanner',
                onPlatformViewCreated: () {
                  _viewCreated = true;
                  _load();
                },
              )
            : null,
      ),
    );

    return Stack(
      children: [
        // Toujours le 1er enfant : l'app n'est jamais reconstruite.
        Positioned.fill(child: widget.child),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          top: _top,
          left: 0,
          right: 0,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: visible ? 1 : 0),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: card,
            builder: (context, t, card) => IgnorePointer(
              // Pendant le glissement, un appui va à la page, jamais à la pub.
              ignoring: !visible || _moving,
              child: ClipRect(
                // Ouverte en entier : on ne coupe pas l'ombre.
                clipBehavior: t < 1 ? Clip.hardEdge : Clip.none,
                child: Align(
                  alignment: Alignment.topCenter,
                  // Jamais 0 pile : la vue garde sa vraie taille (rognée) et
                  // peut charger.
                  heightFactor: t < 0.001 ? 0.001 : t,
                  child: card,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerListener with LevelPlayBannerAdViewListener {
  _BannerListener({
    required this.onLoaded,
    required this.onFailed,
    required this.isVisible,
  });
  final void Function(LevelPlayAdInfo info) onLoaded;
  final bool Function() isVisible;
  final void Function(Object error) onFailed;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => onLoaded(adInfo);

  @override
  void onAdLoadFailed(LevelPlayAdError error) => onFailed(error);

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) =>
      StatsService.ad('impression', 'banner',
          host: StatsService.screen, on: isVisible(), extra: adDetails(adInfo));

  @override
  void onAdDisplayFailed(LevelPlayAdInfo adInfo, LevelPlayAdError error) =>
      StatsService.ad('show_failed', 'banner',
          host: StatsService.screen, error: error, extra: adDetails(adInfo));

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) =>
      StatsService.ad('click', 'banner', host: StatsService.screen);

  @override
  void onAdExpanded(LevelPlayAdInfo adInfo) {}

  @override
  void onAdCollapsed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdLeftApplication(LevelPlayAdInfo adInfo) {}
}
