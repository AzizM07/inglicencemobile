// STATS_V1 — statistiques maison de l'app (écrans, boutons, actions, pubs).
//
// Envoie des événements groupés à https://ing-licence.tn/api/t (même système
// que le site). Rien de personnel : un identifiant anonyme aléatoire, la
// plateforme (android/ios) et la version de l'app.
//
// Types d'événements : page, tap, act, ad, err, ping.   (PUBS_V1 : suivi complet des pubs + bugs)
// En mode debug (flutter run) rien n'est envoyé, sauf avec
//   flutter run --dart-define=STATS_DEBUG=true
//
// Toutes les fonctions publiques sont sans danger : une erreur de stats ne
// doit JAMAIS casser l'app (tout est dans des try/catch).

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dataset_service.dart' show DatasetService;

class StatsService with WidgetsBindingObserver {
  StatsService._();
  static final StatsService _i = StatsService._();

  static const String _endpoint = 'https://ing-licence.tn/api/t';
  static const bool _debugSend =
      bool.fromEnvironment('STATS_DEBUG', defaultValue: false);
  static const Duration _flushEvery = Duration(seconds: 4);
  static const Duration _pingEvery = Duration(seconds: 10);
  static const Duration _sessionIdle = Duration(minutes: 30);
  static const int _maxQueue = 200;
  static const int _perRequest = 20;

  /// 2 = cette version envoie aussi ses bugs et le détail des pubs.
  static const int _trackVersion = 2;

  static bool get _enabled => !kIsWeb && (!kDebugMode || _debugSend);

  /// Chemin de l'écran affiché (utilisé aussi comme « où » pour les pubs).
  static String screen = 'app:/home';

  String _vid = '';
  String _sid = '';
  String _plat = '';
  String _ver = '';
  DateTime _lastActivity = DateTime.now();
  bool _started = false;
  bool _foreground = true;
  bool _flushing = false;
  Timer? _flushTimer;
  Timer? _pingTimer;
  final List<Map<String, dynamic>> _queue = [];
  SharedPreferences? _prefs;

  // ───────────────────────── API publique ─────────────────────────

  /// À appeler une fois au démarrage (sans await : ne bloque rien).
  static Future<void> init() async {
    if (!_enabled || _i._started) return;
    _i._started = true;
    try {
      _i._plat = Platform.isIOS ? 'ios' : 'android';
      final prefs = await SharedPreferences.getInstance();
      _i._prefs = prefs;
      var vid = prefs.getString('il_vid') ?? '';
      final bool firstRunOfStats = vid.length < 6;
      // Vraie nouvelle installation = jamais lancé ET onboarding jamais vu.
      // (Un utilisateur qui met à jour depuis une ancienne version a déjà ce réglage :
      //  il n'est PAS compté comme nouvelle installation.)
      final bool isNewInstall = firstRunOfStats && !prefs.containsKey('onboarding_vu');
      if (firstRunOfStats) {
        vid = _randId(16);
        await prefs.setString('il_vid', vid);
      }
      _i._vid = vid;
      _i._sid = _randId(16);
      try {
        _i._ver = (await PackageInfo.fromPlatform()).version;
      } catch (_) {}
      WidgetsBinding.instance.addObserver(_i);
      _i._flushTimer =
          Timer.periodic(_flushEvery, (_) => _i._flush());
      _i._pingTimer = Timer.periodic(_pingEvery, (_) {
        if (_i._foreground) _i._add('ping', 'ping', screen);
      });
      _i._add('act', 'app_open', screen, extra: {'t': _trackVersion});
      _i._add('page', 'view', screen);
      // Nouvelle installation (une seule fois par appareil) ou mise à jour de l'app.
      if (isNewInstall) {
        _i._add('act', 'first_open', screen, label: _i._ver);
      } else {
        final prev = prefs.getString('il_ver') ?? '';
        if (prev.isNotEmpty && _i._ver.isNotEmpty && prev != _i._ver) {
          _i._add('act', 'app_update', screen, label: '$prev → ${_i._ver}');
        }
      }
      if (_i._ver.isNotEmpty) await prefs.setString('il_ver', _i._ver);
    } catch (e) {
      debugPrint('[STATS] init : $e');
    }
  }

  /// Changement d'écran (onglet ou écran poussé).
  static void page(String path) {
    screen = path;
    if (!_enabled || !_i._started) return;
    _i._add('page', 'view', path);
  }

  /// Retour sur un écran déjà affiché : on met à jour le « où » sans événement.
  static void setScreen(String path) {
    screen = path;
  }

  /// Onglet de la barre du bas.
  static void tab(int i) {
    const paths = ['app:/home', 'app:/score-a', 'app:/score-e'];
    if (i >= 0 && i < paths.length) {
      StatsRouteObserver.tabPath = paths[i];
      page(paths[i]);
    }
  }

  /// Clic sur un bouton.
  static void tap(String label) {
    if (!_enabled || !_i._started) return;
    _i._add('tap', 'click', screen, label: label);
  }

  /// Action clé : calc_scorea, calc_scoree, school_open, reward_unlock…
  static void act(String name, {String? label}) {
    if (!_enabled || !_i._started) return;
    _i._add('act', name, screen, label: label);
  }

  /// Événement de pub. event : request|loaded|failed|impression|click|closed|reward
  /// kind : banner|native|interstitial|rewarded
  /// host : écran qui contient la pub (si connu). L'événement est alors rangé
  /// sous cet écran, et `on` indique si l'utilisateur y était vraiment à cet instant.
  /// on : la pub est-elle vraiment visible ? (sinon calculé d'après l'écran)
  /// extra : détails (ms = temps de chargement, net = réseau, s = secondes à l'écran…)
  static void ad(String event, String kind,
      {Object? error, String? host, bool pool = false, bool? on, Map<String, dynamic>? extra}) {
    // Avant init() (démarrage du SDK) l'événement attend dans la file.
    if (!_enabled) return;
    final cur = screen;
    final x = <String, dynamic>{...?extra};
    if (error != null) {
      final s = error.toString();
      x['err'] = s.length > 180 ? s.substring(0, 180) : s;
    }
    if (host != null) {
      x['cur'] = cur;
      x['on'] = ((on ?? host == cur) && _i._foreground) ? 1 : 0;
    }
    if (pool) x['pool'] = 1;
    _i._add('ad', event, host ?? cur, label: kind, extra: x.isEmpty ? null : x);
  }

  // ───────────────────────── Bugs ─────────────────────────

  static int _errCount = 0;
  static final Set<String> _errSeen = {};

  /// À appeler tout au début de main() : envoie les erreurs de l'app à l'admin
  /// (page « Bugs »). L'app continue exactement comme avant.
  static void catchErrors() {
    if (!_enabled) return;
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      if (!details.silent) error(details.exception, details.stack, kind: 'ecran');
    };
    PlatformDispatcher.instance.onError = (e, st) {
      error(e, st, kind: 'code');
      return false; // comportement normal de Flutter conservé
    };
  }

  /// Un bug : 10 au maximum par lancement, chaque message une seule fois.
  static void error(Object e, StackTrace? st, {String kind = 'code'}) {
    if (!_enabled || _errCount >= 10) return;
    try {
      var msg = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (msg.length > 150) msg = msg.substring(0, 150);
      if (msg.isEmpty || !_errSeen.add(msg)) return;
      // Photo ou données non téléchargées faute de réseau : ce n'est pas un bug.
      if (RegExp('SocketException|Failed host lookup|TimeoutException|Connection (closed|reset|refused)|HandshakeException')
          .hasMatch(msg)) {
        return;
      }
      _errCount++;
      // Les lignes utiles : le code de l'app d'abord, sinon les premières.
      final lines = (st?.toString() ?? '').split('\n').where((l) => l.trim().isNotEmpty).toList();
      final own = lines.where((l) => l.contains('ing_licence')).take(4).toList();
      var where = (own.isEmpty ? lines.take(4) : own).join('\n');
      if (where.length > 500) where = where.substring(0, 500);
      _i._add('err', kind, screen, label: msg, extra: {'err': msg, 'st': where});
    } catch (_) {}
  }

  /// Appelé juste avant que l'app passe en arrière-plan (dernier envoi).
  static VoidCallback? onLeave;

  static bool get inForeground => _i._foreground;

  /// Écran qui contient un widget : nom de la route (app:/…), sinon [fallback].
  static String? hostOf(BuildContext context, String? fallback) {
    try {
      final n = ModalRoute.of(context)?.settings.name;
      if (n != null && n.startsWith('app:/')) return n;
    } catch (_) {}
    return fallback;
  }

  /// Nom d'écran à partir d'un widget (pour les routes sans nom).
  static String nameOf(Object widget) {
    final t = widget.runtimeType.toString();
    switch (t) {
      case 'EcolesScreen':
        return 'app:/ecoles';
      case 'AdmisScreen':
        return 'app:/admis';
      case 'ChanceScreen':
        return 'app:/chance';
    }
    final s = t.replaceAll('_', '').replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}-${m[2]}');
    return 'app:/${s.toLowerCase().replaceAll('-screen', '')}';
  }

  // ───────────────────────── interne ─────────────────────────

  static String _randId(int n) {
    final r = Random.secure();
    const c = '0123456789abcdef';
    return List.generate(n, (_) => c[r.nextInt(16)]).join();
  }

  void _add(String ty, String n, String p, {String? label, Map<String, dynamic>? extra}) {
    try {
      final now = DateTime.now();
      // Session expirée (app restée longtemps en arrière-plan) : nouvelle session.
      if (ty != 'ping' && now.difference(_lastActivity) > _sessionIdle) {
        _sid = _randId(16);
        _lastActivity = now;
        _queue.add(_ev('act', 'app_open', p, null, {'t': _trackVersion}));
      }
      if (ty != 'ping') _lastActivity = now;
      if (_queue.length >= _maxQueue) _queue.removeAt(0);
      _queue.add(_ev(ty, n, p, label, extra));
    } catch (_) {}
  }

  Map<String, dynamic> _ev(String ty, String n, String p, String? l, Map<String, dynamic>? x) {
    final m = <String, dynamic>{
      't': DateTime.now().millisecondsSinceEpoch,
      'ty': ty,
      'n': n,
      'p': p,
    };
    if (l != null && l.isNotEmpty) m['l'] = l;
    if (x != null) m['x'] = x;
    return m;
  }

  Future<void> _flush() async {
    if (_flushing || _queue.isEmpty || !_started) return;
    _flushing = true;
    try {
      while (_queue.isNotEmpty) {
        final n = _queue.length < _perRequest ? _queue.length : _perRequest;
        final batch = _queue.sublist(0, n);
        final body = jsonEncode({
          'src': 'app',
          'vid': _vid,
          'sid': _sid,
          'plat': _plat,
          'ver': _ver,
          'ev': batch,
        });
        final res = await http
            .post(
              Uri.parse(_endpoint),
              headers: {
                'Content-Type': 'application/json',
                'X-App-Token': DatasetService.kAppToken,
              },
              body: body,
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          _queue.removeRange(0, n);
        } else if (res.statusCode >= 400 && res.statusCode < 500) {
          _queue.removeRange(0, n); // rejeté : inutile de réessayer
          break;
        } else {
          break; // erreur serveur : on réessaiera
        }
      }
    } catch (_) {
      // réseau coupé : on garde la file et on réessaiera
    } finally {
      _flushing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      try {
        onLeave?.call();
      } catch (_) {}
      _flush();
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════
//  Suivi des écrans poussés (routes nommées « app:/… »)
// ═══════════════════════════════════════════════════════════════════════
class StatsRouteObserver extends NavigatorObserver {
  static String tabPath = 'app:/home';

  static String? _name(Route<dynamic>? r) {
    final n = r?.settings.name;
    return (n != null && n.startsWith('app:/')) ? n : null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    try {
      final n = _name(route);
      if (n == null) return;
      StatsService.page(n);
      if (n.startsWith('app:/ecole/')) {
        StatsService.act('school_open', label: n.substring('app:/ecole/'.length));
      }
    } catch (_) {}
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    try {
      final n = _name(previousRoute);
      StatsService.setScreen(n ?? tabPath);
    } catch (_) {}
  }
}

// ═══════════════════════════════════════════════════════════════════════
//  Capture automatique des boutons touchés
// ═══════════════════════════════════════════════════════════════════════
// Au relâchement du doigt (sans glissement), on regarde l'objet touché : si
// c'est un élément qui réagit au toucher (bouton, carte, onglet), on lit le
// premier texte qu'il contient et on l'envoie comme « bouton cliqué ».
class StatsTapCapture extends StatefulWidget {
  const StatsTapCapture({super.key, required this.child});
  final Widget child;
  @override
  State<StatsTapCapture> createState() => _StatsTapCaptureState();
}

class _StatsTapCaptureState extends State<StatsTapCapture> {
  Offset? _down;
  DateTime? _downAt;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _down = e.position;
        _downAt = DateTime.now();
      },
      onPointerUp: (e) {
        try {
          final d = _down;
          final t = _downAt;
          _down = null;
          _downAt = null;
          if (d == null || t == null) return;
          if ((e.position - d).distance > 18) return; // glissement
          if (DateTime.now().difference(t) > const Duration(milliseconds: 700)) return;
          final result = HitTestResult();
          WidgetsBinding.instance.hitTestInView(result, e.position, e.viewId);
          for (final entry in result.path) {
            final target = entry.target;
            if (target is RenderSemanticsGestureHandler && target.onTap != null) {
              StatsService.tap(_labelOf(target));
              return;
            }
          }
        } catch (_) {}
      },
      child: widget.child,
    );
  }

  static String _labelOf(RenderObject root) {
    String? found;
    void visit(RenderObject o) {
      if (found != null) return;
      if (o is RenderParagraph) {
        final raw = o.text.toPlainText();
        // enlève les icônes (zone privée Unicode) et les espaces en trop
        final s = raw
            .replaceAll(RegExp(r'[\uE000-\uF8FF]'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (s.isNotEmpty) {
          found = s.length > 40 ? s.substring(0, 40) : s;
          return;
        }
      }
      o.visitChildren(visit);
    }

    visit(root);
    return found ?? '(sans texte)';
  }
}
