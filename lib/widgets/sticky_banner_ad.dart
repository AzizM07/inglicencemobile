// sticky_banner_ad.dart — Bannière 320x50 COLLÉE sous l'en-tête (STICKY_BANNER_V1)
// Meta via Unity LevelPlay.
//
//   Column(children: [
//     AppHeader(...),
//     StickyBannerAd(active: widget.active),   // ← ici
//     Expanded(child: ListView(...)),
//   ])
//
//  • elle est HORS de la liste : elle reste collée pendant tout le scroll ;
//  • tant qu'elle n'est pas chargée, elle ne prend AUCUNE place (0 px) : la
//    vue pub existe quand même (taille réelle, rognée à 0) car une bannière
//    ne peut se charger que si sa vue est créée ;
//  • quand elle est chargée, elle s'ouvre en douceur (280 ms) ;
//  • chargement lancé dans onPlatformViewCreated (méthode recommandée par
//    la doc LevelPlay) ;
//  • [active] : false = onglet pas encore ouvert (IndexedStack) → on ne
//    démarre rien. Dès que l'onglet s'ouvre une première fois, ça démarre ;
//  • si aucune pub : 3 nouvelles tentatives espacées de 20 s, puis on laisse
//    fermé (aucun trou dans l'écran).
//
// Logs : [ADS] ✅ Bannière chargée  +  [ADS-T] bannière collée …

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../services/ad_service.dart';
import '../screens/levelplay_test_screen.dart' show LevelPlayService;
import '../services/stats_service.dart';

class StickyBannerAd extends StatefulWidget {
  const StickyBannerAd({super.key, this.active = true, this.host});

  /// false tant que l'écran n'est pas visible la première fois.
  final bool active;

  /// Écran qui contient la bannière (stats). Le nom de la route est utilisé en priorité.
  final String? host;

  @override
  State<StickyBannerAd> createState() => _StickyBannerAdState();
}

class _StickyBannerAdState extends State<StickyBannerAd> {
  final GlobalKey<LevelPlayBannerAdViewState> _key =
      GlobalKey<LevelPlayBannerAdViewState>();
  late final _StickyListener _listener = _StickyListener(
    onLoaded: _onLoaded,
    onFailed: _onFailed,
  );

  final Stopwatch _sw = Stopwatch();
  Timer? _retryTimer;
  bool _started = false; // l'écran a été visible au moins une fois
  bool _ready = false; // LevelPlay initialisé → la vue peut exister
  bool _loaded = false; // une pub est là → on ouvre la place
  int _retries = 0;

  @override
  void initState() {
    super.initState();
    if (widget.active) _start();
  }

  String? _host; // STATS_V2

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host = StatsService.hostOf(context, widget.host); // STATS_V2
    _listener.host = _host;
  }

  @override
  void didUpdateWidget(StickyBannerAd old) {
    super.didUpdateWidget(old);
    if (widget.active && !_started) _start();
  }

  void _start() {
    if (_started) return;
    _started = true;
    if (!AdIds.enabled) return;
    _sw.start();
    LevelPlayService.instance.ensureInit().then((ok) {
      if (!mounted) return;
      if (!ok) {
        logAdError('Bannière', 'init LevelPlay', host: _host);
        return;
      }
      debugPrint('[ADS-T] bannière collée : SDK prêt après ${_sw.elapsedMilliseconds} ms');
      setState(() => _ready = true);
    });
  }

  void _loadNow() {
    final s = _key.currentState;
    if (s == null) {
      debugPrint('[ADS-T] bannière collée : vue pas prête, loadAd ignoré');
      return;
    }
    StatsService.ad('request', 'banner', host: _host); // STATS_V1
    StatsService.ad('request', 'banner'); // STATS_V1
    s.loadAd();
  }

  void _onLoaded() {
    logAdLoaded('Bannière', host: _host);
    debugPrint('[ADS-T] bannière collée chargée : ${_sw.elapsedMilliseconds} ms après le début');
    _retryTimer?.cancel();
    if (mounted && !_loaded) setState(() => _loaded = true);
  }

  void _onFailed(Object e) {
    logAdError('Bannière', e, host: _host);
    if (_loaded || _retries >= 3 || !mounted) return;
    _retries++;
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 20), () {
      if (mounted && !_loaded) _loadNow();
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    try {
      _key.currentState?.destroy();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();

    final double w = LevelPlayAdSize.BANNER.width.toDouble();
    final double h = LevelPlayAdSize.BANNER.height.toDouble();

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: _loaded ? 1 : 0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          // Jamais 0 pile : la vue garde sa vraie taille (rognée) et peut charger.
          heightFactor: t < 0.001 ? 0.001 : t,
          child: child,
        ),
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFE9ECF7))),
        ),
        child: Center(
          child: SizedBox(
            width: w,
            height: h,
            child: LevelPlayBannerAdView(
              key: _key,
              adUnitId: AdIds.banner,
              adSize: LevelPlayAdSize.BANNER,
              listener: _listener,
              placementName: 'DefaultBanner',
              onPlatformViewCreated: _loadNow,
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyListener with LevelPlayBannerAdViewListener {
  _StickyListener({required this.onLoaded, required this.onFailed});
  String? host; // STATS_V2
  final VoidCallback onLoaded;
  final void Function(Object error) onFailed;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => onLoaded();

  @override
  void onAdLoadFailed(LevelPlayAdError error) => onFailed(error);

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'banner', host: host); // STATS_V1

  @override
  void onAdDisplayFailed(LevelPlayAdInfo adInfo, LevelPlayAdError error) {}

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'banner', host: host); // STATS_V1

  @override
  void onAdExpanded(LevelPlayAdInfo adInfo) {}

  @override
  void onAdCollapsed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdLeftApplication(LevelPlayAdInfo adInfo) {}
}
