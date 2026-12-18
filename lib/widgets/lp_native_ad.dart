// lp_native_ad.dart — Pub native Meta (via Unity LevelPlay), PRÉCHARGÉE.
//
// Une case = une pub prise dans la réserve (NativePreloader) : si elle est
// déjà chargée, elle s'affiche tout de suite. Sinon : cadre gris le temps du
// chargement, et le bloc se referme si aucune pub n'arrive (10 s).
// wantKeepAlive : la pub n'est ni rechargée ni détruite au scroll.
//
// Réglage du placement : AdIds.nativePlacement (services/ad_service.dart).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import '../services/ad_service.dart';
import '../screens/levelplay_test_screen.dart' show LevelPlayService;
import 'native_ad_preload.dart';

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
  PooledNativeAd? _entry;
  bool _loaded = false;
  bool _failed = false;
  bool _preloaded = false; // la pub était déjà chargée avant la vue
  bool _retried = false;
  Timer? _timeout;
  final AdWatchdog _watchdog = AdWatchdog();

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
      _attach();
    });
  }

  void _attach() {
    final e = NativePreloader.instance.take(placement: AdIds.nativePlacement);
    e.onChange = () => _onEntry(e);
    _preloaded = e.loaded;
    setState(() {
      _entry = e;
      _loaded = e.loaded;
      _failed = e.failed;
    });
  }

  void _onEntry(PooledNativeAd e) {
    if (!mounted) return;
    if (e.loaded) {
      logAdLoaded('Natif');
      setState(() => _loaded = true);
    } else if (e.failed) {
      logAdError('Natif', e.error ?? 'échec');
      setState(() => _failed = true);
    }
  }

  void _onViewCreated() {
    final e = _entry;
    if (e == null) return;
    e.start(); // sans effet si déjà lancée par le préchargement
    if (_preloaded && !_retried) {
      // Sécurité : pub préchargée restée 6 s visible sans impression → pub neuve.
      _watchdog.watch(() => context, e, () {
        if (!mounted || _retried) return;
        _retried = true;
        final fresh = NativePreloader.instance
            .create(start: false, placement: AdIds.nativePlacement);
        e.destroy();
        fresh.onChange = () => _onEntry(fresh);
        setState(() {
          _entry = fresh;
          _loaded = false;
          _preloaded = false;
        });
      });
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _watchdog.cancel();
    _entry?.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // requis par AutomaticKeepAliveClientMixin

    if (_failed) return const SizedBox.shrink();

    final e = _entry;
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
                  if (e != null)
                    LevelPlayNativeAdView(
                      key: ObjectKey(e),
                      nativeAd: e.ad,
                      templateType: widget.template,
                      width: w,
                      height: widget.height,
                      onPlatformViewCreated: _onViewCreated,
                    ),
                  // Cadre clair tant que la pub n'est pas chargée.
                  if (!_loaded) const ColoredBox(color: Color(0xFFF1F3FA)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
