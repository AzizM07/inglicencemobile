// GATE_V1 — blocage des anciennes versions de l'app (et mode maintenance).
//
// Au lancement et au retour au premier plan, l'app demande à
//   https://ing-licence.tn/api/app-config?plat=android|ios&ver=1.0.1
// ce qu'elle doit faire :
//   ok          → rien
//   soft        → petit bandeau « nouvelle version », on peut continuer
//   force       → écran bloquant « Mettre à jour » (bouton vers le store)
//   maintenance → écran bloquant « en maintenance » (bouton Réessayer)
// Réglages : admin du site, onglet « Versions ».
//
// Sécurité : si le serveur ne répond pas, l'app N'EST PAS bloquée
// (sauf si elle avait déjà été bloquée pour CETTE version : le blocage est
// mémorisé, pour qu'on ne puisse pas le contourner en coupant le réseau).

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dataset_service.dart' show DatasetService;

enum GateStatus { ok, soft, force, maintenance }

class GateState {
  const GateState(this.status, {this.message = '', this.url = ''});
  final GateStatus status;
  final String message;
  final String url;
}

class VersionGate with WidgetsBindingObserver {
  VersionGate._();
  static final VersionGate _i = VersionGate._();

  static const String _endpoint = 'https://ing-licence.tn/api/app-config';
  static const String _cacheKey = 'gate_force_cache';
  static final ValueNotifier<GateState> state =
      ValueNotifier<GateState>(const GateState(GateStatus.ok));

  static String _ver = '';
  static DateTime? _lastCheck;
  static bool _softDismissed = false;
  static bool _observing = false;

  /// À appeler dans main(), avant runApp : charge le blocage mémorisé (rapide)
  /// puis lance la vérification réseau en arrière-plan.
  static Future<void> init() async {
    try {
      _ver = (await PackageInfo.fromPlatform()).version;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        if (m['ver'] == _ver) {
          state.value = GateState(GateStatus.force,
              message: (m['message'] ?? '') as String, url: (m['url'] ?? '') as String);
        } else {
          await prefs.remove(_cacheKey); // l'app a été mise à jour
        }
      }
      if (!_observing) {
        _observing = true;
        WidgetsBinding.instance.addObserver(_i);
      }
    } catch (e) {
      debugPrint('[GATE] init : $e');
    }
    unawaited(check());
  }

  /// Interroge le serveur. Silencieux en cas d'erreur (jamais de blocage par erreur).
  static Future<void> check() async {
    try {
      if (_ver.isEmpty) _ver = (await PackageInfo.fromPlatform()).version;
      _lastCheck = DateTime.now();
      final uri = Uri.parse(_endpoint).replace(queryParameters: {
        'plat': Platform.isIOS ? 'ios' : 'android',
        'ver': _ver,
      });
      final res = await http
          .get(uri, headers: {'X-App-Token': DatasetService.kAppToken})
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final m = jsonDecode(res.body) as Map<String, dynamic>;
      final st = (m['status'] ?? 'ok') as String;
      final msg = (m['message'] ?? '') as String;
      final url = (m['url'] ?? '') as String;
      final prefs = await SharedPreferences.getInstance();
      switch (st) {
        case 'force':
          await prefs.setString(_cacheKey, jsonEncode({'ver': _ver, 'message': msg, 'url': url}));
          state.value = GateState(GateStatus.force, message: msg, url: url);
          break;
        case 'maintenance':
          state.value = GateState(GateStatus.maintenance, message: msg, url: url);
          break;
        case 'soft':
          await prefs.remove(_cacheKey);
          state.value = _softDismissed
              ? const GateState(GateStatus.ok)
              : GateState(GateStatus.soft, message: msg, url: url);
          break;
        default:
          await prefs.remove(_cacheKey);
          state.value = const GateState(GateStatus.ok);
      }
    } catch (e) {
      debugPrint('[GATE] vérification ignorée : $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    final t = _lastCheck;
    if (t == null || DateTime.now().difference(t) > const Duration(minutes: 5)) {
      unawaited(check());
    }
  }

  static String _defaultUrl() => Platform.isIOS
      ? 'https://apps.apple.com/app/id6822934534'
      : 'https://play.google.com/store/apps/details?id=tn.inglicence.app';

  static Future<void> _openStore(String url) async {
    try {
      await launchUrl(Uri.parse(url.isEmpty ? _defaultUrl() : url),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[GATE] ouverture du store : $e');
    }
  }

  /// À mettre dans MaterialApp.builder : affiche l'écran bloquant par-dessus l'app.
  static Widget wrap(Widget child) => _GateHost(child: child);
}

class _GateHost extends StatelessWidget {
  const _GateHost({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GateState>(
      valueListenable: VersionGate.state,
      builder: (context, s, _) {
        return Stack(
          children: [
            child,
            if (s.status == GateStatus.force || s.status == GateStatus.maintenance)
              Positioned.fill(child: _BlockScreen(state: s)),
            if (s.status == GateStatus.soft)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: SafeArea(child: _SoftBanner(state: s)),
              ),
          ],
        );
      },
    );
  }
}

class _BlockScreen extends StatelessWidget {
  const _BlockScreen({required this.state});
  final GateState state;

  @override
  Widget build(BuildContext context) {
    final maint = state.status == GateStatus.maintenance;
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(maint ? Icons.build_circle_outlined : Icons.system_update_alt_rounded,
                    size: 72, color: primary),
                const SizedBox(height: 22),
                Text(maint ? 'Maintenance en cours' : 'Mise à jour requise',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF111827))),
                const SizedBox(height: 12),
                Text(state.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, height: 1.4, color: Color(0xFF4B5563))),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () => maint
                        ? VersionGate.check()
                        : VersionGate._openStore(state.url),
                    child: Text(maint ? 'Réessayer' : 'Mettre à jour',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftBanner extends StatelessWidget {
  const _SoftBanner({required this.state});
  final GateState state;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      color: const Color(0xFF111827),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(state.message,
                  style: const TextStyle(color: Colors.white, fontSize: 14)),
            ),
            TextButton(
              onPressed: () => VersionGate._openStore(state.url),
              child: const Text('Mettre à jour'),
            ),
            IconButton(
              onPressed: () {
                VersionGate._softDismissed = true;
                VersionGate.state.value = const GateState(GateStatus.ok);
              },
              icon: const Icon(Icons.close, color: Colors.white70, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
