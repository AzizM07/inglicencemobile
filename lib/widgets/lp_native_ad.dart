// lp_native_ad.dart — Pub native Meta (via Unity LevelPlay).
//
// NATIVE_COLLAPSE_V1
// NATIVE_COLLAPSE_V2 : le délai de 30 s démarre APRÈS l'init LevelPlay
// (sur données mobiles l'init peut prendre 60 s : la pub arrive quand même).
//
// • AUCUN espace réservé tant que la pub n'est pas chargée : la vue LevelPlay
//   existe déjà (obligatoire, LevelPlay ne charge pas sans vue) mais elle est
//   repliée à 0 px. Dès que la pub arrive, le bloc s'ouvre en douceur.
// • Si rien n'arrive 30 s après l'init : le bloc reste fermé (l'utilisateur ne voit rien).
// • wantKeepAlive : la pub n'est ni rechargée ni détruite au scroll ni quand
//   on change d'onglet (les 3 onglets sont dans un IndexedStack → leurs pubs
//   chargent en parallèle dès l'ouverture de l'app).
// • Logs [ADS-T] lus par scripts/measure-ads.ps1.
//
// Réglage du placement : AdIds.nativePlacement (services/ad_service.dart).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../services/ad_service.dart';
import '../screens/levelplay_test_screen.dart' show LevelPlayService;
import 'native_ad_preload.dart';
import '../services/first_launch.dart'; // FIRST_LAUNCH_V1

class LpNativeAdView extends StatefulWidget {
  const LpNativeAdView({
    super.key,
    this.height = 270,
    this.template = LevelPlayTemplateType.MEDIUM,
    this.radius = 18,
    this.topSpacing = 0,
  });

  /// Hauteur du bloc une fois ouvert (MEDIUM ≈ 270, SMALL ≈ 120).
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
  static const Duration _giveUp = Duration(seconds: 30);

  PooledNativeAd? _entry;
  bool _loaded = false;
  bool _failed = false;
  Timer? _timeout;
  final DateTime _openedAt = DateTime.now();

  @override
  bool get wantKeepAlive => true;

  int get _ms => DateTime.now().difference(_openedAt).inMilliseconds;

  @override
  void initState() {
    super.initState();
    FirstLaunch.onboarding.addListener(_onHold); // FIRST_LAUNCH_V1
    if (!AdIds.enabled) {
      _failed = true;
      return;
    }
    // Pas de délai pendant l'init : tant que LevelPlay n'est pas prêt, le bloc
    // reste simplement fermé (0 px), sans abandonner.
    LevelPlayService.instance.ensureInit().then((ok) {
      if (!mounted) return;
      if (!ok) {
        debugPrint('[ADS-T] init LevelPlay échouée après $_ms ms (bloc resté fermé)');
        setState(() => _failed = true);
        return;
      }
      debugPrint('[ADS-T] bloc ouvert → SDK prêt : $_ms ms');
      _timeout = Timer(_giveUp, () {
        if (mounted && !_loaded) {
          debugPrint('[ADS-T] ⏱ abandon : aucune pub ${_giveUp.inSeconds} s après l\'init (bloc resté fermé)');
          setState(() => _failed = true);
        }
      });
      final e = NativePreloader.instance.take(placement: AdIds.nativePlacement);
      e.onChange = () => _onEntry(e);
      setState(() {
        _entry = e;
        _loaded = e.loaded;
        _failed = e.failed;
      });
    });
  }

  void _onEntry(PooledNativeAd e) {
    if (!mounted) return;
    if (e.loaded && !_loaded) {
      logAdLoaded('Natif');
      debugPrint('[ADS-T] bloc ouvert → pub chargée : $_ms ms');
      _timeout?.cancel();
      setState(() => _loaded = true);
    } else if (e.failed) {
      logAdError('Natif', e.error ?? 'échec');
      setState(() => _failed = true);
    }
  }

  // FIRST_LAUNCH_V1 : la pub reste fermée tant que la bienvenue couvre l'accueil.
  void _onHold() {
    if (mounted) setState(() {});
  }

  void _onViewCreated() {
    _entry?.start(); // lance loadAd() maintenant que la vue existe
  }

  @override
  void dispose() {
    FirstLaunch.onboarding.removeListener(_onHold); // FIRST_LAUNCH_V1
    _timeout?.cancel();
    _entry?.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // requis par AutomaticKeepAliveClientMixin

    final e = _entry;
    if (_failed || e == null) return const SizedBox.shrink();

    // La vue garde sa VRAIE taille (sinon LevelPlay ne charge pas), mais elle
    // est repliée par Align(heightFactor) tant que la pub n'est pas là.
    final Widget ad = Padding(
      padding: EdgeInsets.only(top: widget.topSpacing),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: ColoredBox(
          color: Colors.white,
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, c) {
                final double w = c.maxWidth.isFinite ? c.maxWidth : 320;
                return LevelPlayNativeAdView(
                  key: ObjectKey(e),
                  nativeAd: e.ad,
                  templateType: widget.template,
                  width: w,
                  height: widget.height,
                  onPlatformViewCreated: _onViewCreated,
                );
              },
            ),
          ),
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _loaded && !FirstLaunch.onboarding.value ? 1 : 0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      child: ad,
      builder: (context, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          // 0.001 et pas 0 : la vue reste « dessinée » donc bien créée côté Android.
          heightFactor: t < 0.001 ? 0.001 : t,
          child: child,
        ),
      ),
    );
  }
}
