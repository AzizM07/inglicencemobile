// native_ad_manager.dart
//
// Les natifs passent maintenant par Meta (Unity LevelPlay) : chaque pub se
// charge dans son propre widget (LpNativeAdView, widgets/lp_native_ad.dart),
// qui la garde en mémoire au scroll (wantKeepAlive).
//
// Ce fichier garde les mêmes noms qu'avant (NativeAdManager, InFeedNativeAd)
// pour que les écrans Score E / Les admis / Les écoles continuent de
// fonctionner sans changement :
//  • NativeAdManager ne sert plus qu'à porter le plafond [maxAds] ;
//  • InFeedNativeAd affiche une pub native à l'emplacement d'un slot.

import 'package:flutter/material.dart';

import '../widgets/lp_native_ad.dart';

class NativeAdManager {
  NativeAdManager({
    // Anciens paramètres AdMob, ignorés (gardés pour compatibilité).
    String adUnitId = '',
    String factoryId = '',
    this.maxAds = 3,
  });

  final int maxAds;

  /// Plus de préchargement central : chaque pub se charge à l'affichage.
  void preload(int count) {}

  void dispose() {}
}

/// Affiche une pub native Meta à l'emplacement [slotIndex] (au-delà de
/// [NativeAdManager.maxAds], rien n'est affiché).
class InFeedNativeAd extends StatelessWidget {
  const InFeedNativeAd({
    super.key,
    required this.manager,
    required this.slotIndex,
    this.height = 270,
  });

  final NativeAdManager manager;
  final int slotIndex;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (slotIndex >= manager.maxAds) return const SizedBox.shrink();
    return LpNativeAdView(height: height, topSpacing: 14);
  }
}
