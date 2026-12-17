import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// ═══════════════════════════════════════════════════════════════════════
///  MISE À JOUR « FLEXIBLE » — bandeau non bloquant, Android + iOS
/// ═══════════════════════════════════════════════════════════════════════
///
///  • Android : API officielle Google Play (in_app_update), mode FLEXIBLE.
///    La nouvelle version se télécharge en arrière-plan pendant que
///    l'utilisateur continue d'utiliser l'app ; une fois prête, un bandeau
///    « Mise à jour prête — Installer » apparaît.
///    ⚠ Ne fonctionne que pour une app installée DEPUIS le Play Store
///    (pas en `flutter run`).
///
///  • iOS : pas d'API Apple équivalente. On interroge l'App Store
///    (itunes.apple.com/lookup) ; si la version publiée est plus récente
///    que celle installée, un bandeau « Nouvelle version disponible —
///    Mettre à jour » ouvre la fiche App Store.
///
///  Brancher dans main.dart :
///    MaterialApp(scaffoldMessengerKey: UpdateService.messengerKey, ...)
///  puis appeler UpdateService.check() une fois l'app affichée.
class UpdateService {
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static const String _iosBundleId = 'tn.inglicence.app';
  static const String _iosCountry = 'tn';
  static const String _iosFallbackUrl =
      'https://apps.apple.com/app/id6822934534';

  static bool _checked = false;

  /// À appeler une seule fois par lancement. Silencieux en cas d'erreur
  /// (pas de réseau, app pas encore publiée, etc.).
  static Future<void> check() async {
    if (_checked) return;
    _checked = true;
    try {
      if (Platform.isAndroid) {
        await _checkAndroid();
      } else if (Platform.isIOS) {
        await _checkIos();
      }
    } catch (e) {
      debugPrint('Vérification de mise à jour ignorée : $e');
    }
  }

  // ─────────────────────────────── Android ───────────────────────────────

  static Future<void> _checkAndroid() async {
    final info = await InAppUpdate.checkForUpdate();
    if (info.updateAvailability != UpdateAvailability.updateAvailable) return;
    if (!info.flexibleUpdateAllowed) return;

    // Téléchargement en arrière-plan (Google affiche sa propre petite
    // fenêtre de confirmation au départ).
    final result = await InAppUpdate.startFlexibleUpdate();
    if (result != AppUpdateResult.success) return;

    _showBanner(
      message: 'La nouvelle version est prête.',
      actionLabel: 'Installer',
      onAction: () => InAppUpdate.completeFlexibleUpdate(),
    );
  }

  // ───────────────────────────────── iOS ─────────────────────────────────

  static Future<void> _checkIos() async {
    final uri = Uri.parse(
      'https://itunes.apple.com/lookup'
      '?bundleId=$_iosBundleId&country=$_iosCountry'
      '&t=${DateTime.now().millisecondsSinceEpoch}', // évite le cache
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return;

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final results = (data['results'] as List?) ?? const [];
    if (results.isEmpty) return; // app pas encore publiée dans ce pays

    final store = results.first as Map<String, dynamic>;
    final String storeVersion = (store['version'] ?? '') as String;
    final String storeUrl =
        (store['trackViewUrl'] as String?) ?? _iosFallbackUrl;

    final installed = (await PackageInfo.fromPlatform()).version;
    if (!_isNewer(storeVersion, installed)) return;

    _showBanner(
      message: 'Une nouvelle version est disponible.',
      actionLabel: 'Mettre à jour',
      onAction: () => launchUrl(
        Uri.parse(storeUrl),
        mode: LaunchMode.externalApplication,
      ),
    );
  }

  /// true si [a] > [b] (comparaison « 1.2.10 » > « 1.2.9 »).
  static bool _isNewer(String a, String b) {
    List<int> parse(String v) => v
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final pa = parse(a), pb = parse(b);
    for (int i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  // ─────────────────────────────── Bandeau ───────────────────────────────

  static void _showBanner({
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final messenger = messengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.system_update_rounded,
                  color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
          action: SnackBarAction(
            label: actionLabel,
            textColor: const Color(0xFFFF8A7D), // corail de l'app
            onPressed: onAction,
          ),
          behavior: SnackBarBehavior.floating,
          // Au-dessus de la navbar « encoche + bulle » (~91 px).
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 104),
          backgroundColor: const Color(0xFF14183A), // navy de l'app
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 12),
        ),
      );
  }
}