// anchored_banner_ad.dart — Bannière pub FIXE en bas de l'écran (Meta via
// Unity LevelPlay, 320x50).
//
//   Scaffold(
//     bottomNavigationBar: const AnchoredBannerAd(),
//     body: ...,
//   )
//
//  • reste visible quel que soit le scroll (elle est hors de la liste) ;
//  • pendant le chargement : la place de la bannière est réservée (la pub
//    ne peut se charger que si elle est à l'écran) ;
//  • en cas d'échec (aucune pub) : la bannière se referme complètement ;
//  • [safeArea] : true = laisse la zone de la barre système Android (écrans
//    sans barre de navigation) ; false = quand une barre d'onglets est
//    posée juste dessous (accueil / Score A / Score E).

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../services/ad_service.dart';
import '../screens/levelplay_test_screen.dart' show LevelPlayService;
import '../services/stats_service.dart';

class AnchoredBannerAd extends StatefulWidget {
  const AnchoredBannerAd({super.key, this.safeArea = true});

  final bool safeArea;

  @override
  State<AnchoredBannerAd> createState() => _AnchoredBannerAdState();
}

class _AnchoredBannerAdState extends State<AnchoredBannerAd> {
  final GlobalKey<LevelPlayBannerAdViewState> _key =
      GlobalKey<LevelPlayBannerAdViewState>();
  late final _BannerListener _listener = _BannerListener(
    onLoaded: () => logAdLoaded('Bannière'),
    onFailed: (e) {
      logAdError('Bannière', e);
      if (mounted) setState(() => _failed = true);
    },
  );

  bool _ready = false; // LevelPlay initialisé
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (!AdIds.enabled) {
      _failed = true;
      return;
    }
    LevelPlayService.instance.ensureInit().then((ok) {
      if (!mounted) return;
      if (!ok) {
        setState(() => _failed = true);
        return;
      }
      setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    try {
      _key.currentState?.destroy();
    } catch (_) {}
    super.dispose();
  }

  Widget _wrapSafe(Widget child) =>
      widget.safeArea ? SafeArea(top: false, child: child) : child;

  @override
  Widget build(BuildContext context) {
    // Pas de pub (échec / pas d'IDs) ou SDK pas encore prêt : on ne prend
    // aucune place (seulement la zone de la barre système si demandée).
    if (_failed || !_ready) {
      return _wrapSafe(const SizedBox(width: double.infinity, height: 0));
    }

    final double w = LevelPlayAdSize.BANNER.width.toDouble();
    final double h = LevelPlayAdSize.BANNER.height.toDouble();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE6E8F0))),
      ),
      child: _wrapSafe(
        SizedBox(
          width: double.infinity,
          height: h,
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
                onPlatformViewCreated: () {
                  StatsService.ad('request', 'banner'); // STATS_V1
                  _key.currentState?.loadAd();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerListener with LevelPlayBannerAdViewListener {
  _BannerListener({required this.onLoaded, required this.onFailed});
  final VoidCallback onLoaded;
  final void Function(Object error) onFailed;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => onLoaded();

  @override
  void onAdLoadFailed(LevelPlayAdError error) => onFailed(error);

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'banner'); // STATS_V1

  @override
  void onAdDisplayFailed(LevelPlayAdInfo adInfo, LevelPlayAdError error) {}

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'banner'); // STATS_V1

  @override
  void onAdExpanded(LevelPlayAdInfo adInfo) {}

  @override
  void onAdCollapsed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdLeftApplication(LevelPlayAdInfo adInfo) {}
}
