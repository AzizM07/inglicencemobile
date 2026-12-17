// lp_native_ad.dart — Pub native Meta (via Unity LevelPlay).
//
// Remplace les natifs AdMob. Un widget = une pub :
//  • elle se charge toute seule dès que LevelPlay est prêt ;
//  • pendant le chargement : un cadre gris clair de la même taille ;
//  • si aucune pub n'est disponible (ou après 10 s) : le bloc se referme
//    complètement (aucun trou dans la liste) ;
//  • wantKeepAlive : la pub n'est ni rechargée ni détruite quand on scrolle.
//
// Réglage du nom de placement : AdIds.nativePlacement (services/ad_service.dart).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../services/ad_service.dart';
import '../screens/levelplay_test_screen.dart' show LevelPlayService;

class LpNativeAdView extends StatefulWidget {
  const LpNativeAdView({
    super.key,
    this.height = 270,
    this.template = LevelPlayTemplateType.MEDIUM,
    this.radius = 18,
    this.topSpacing = 0,
  });

  /// Hauteur du bloc (MEDIUM ≈ 270, SMALL ≈ 120).
  final double height;
  final LevelPlayTemplateType template;
  final double radius;

  /// Espace au-dessus, compté seulement quand la pub est visible.
  final double topSpacing;

  @override
  State<LpNativeAdView> createState() => _LpNativeAdViewState();
}

class _LpNativeAdViewState extends State<LpNativeAdView>
    with AutomaticKeepAliveClientMixin {
  LevelPlayNativeAd? _ad;
  bool _loaded = false;
  bool _failed = false;
  Timer? _timeout;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (!AdIds.enabled) {
      _failed = true;
      return;
    }
    _timeout = Timer(const Duration(seconds: 10), () {
      if (mounted && !_loaded) setState(() => _failed = true);
    });
    LevelPlayService.instance.ensureInit().then((ok) {
      if (!mounted) return;
      if (!ok) {
        setState(() => _failed = true);
        return;
      }
      _create();
    });
  }

  void _create() {
    if (_ad != null) return;
    var builder = LevelPlayNativeAd.builder();
    if (AdIds.nativePlacement.isNotEmpty) {
      builder = builder.withPlacementName(AdIds.nativePlacement);
    }
    final ad = builder
        .withListener(_NativeListener(
          onLoaded: () {
            logAdLoaded('Natif');
            if (mounted) setState(() => _loaded = true);
          },
          onFailed: (msg) {
            logAdError('Natif', msg);
            if (mounted) setState(() => _failed = true);
          },
        ))
        .build();
    setState(() => _ad = ad);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    try {
      _ad?.destroyAd();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // requis par AutomaticKeepAliveClientMixin

    if (_failed) return const SizedBox.shrink();

    final ad = _ad;
    return Padding(
      padding: EdgeInsets.only(top: widget.topSpacing),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, c) {
              final double w = c.maxWidth.isFinite ? c.maxWidth : 320;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (ad != null)
                    LevelPlayNativeAdView(
                      nativeAd: ad,
                      templateType: widget.template,
                      width: w,
                      height: widget.height,
                      onPlatformViewCreated: () => ad.loadAd(),
                    ),
                  // Cadre clair tant que la pub n'est pas chargée.
                  if (!_loaded)
                    const ColoredBox(color: Color(0xFFF1F3FA)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NativeListener extends LevelPlayNativeAdListener {
  _NativeListener({required this.onLoaded, required this.onFailed});
  final VoidCallback onLoaded;
  final void Function(String message) onFailed;

  @override
  void onAdLoaded(LevelPlayNativeAd nativeAd, AdInfo adInfo) => onLoaded();

  @override
  void onAdLoadFailed(LevelPlayNativeAd nativeAd, IronSourceError error) =>
      onFailed(error.toString());

  @override
  void onAdClicked(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}

  @override
  void onAdImpression(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}
}
