// levelplay_test_screen.dart
//
// ÉCRAN DE TEST TEMPORAIRE — Unity LevelPlay
// ─────────────────────────────────────────────────────────────────────────
// But : vérifier sur un vrai téléphone que les blocs LevelPlay renvoient
// vraiment des pubs (ce qu'AdMob ne faisait pas), AVANT de migrer toute
// l'app. AdMob reste en place ailleurs dans l'app pendant ce test.
//
// Accès : appui long sur la bulle corail de la barre du bas
// (uniquement quand kAdsTestMode == true dans main.dart).
//
// Chaque événement s'affiche dans la console en bas de l'écran ET dans le
// terminal de `flutter run` avec le préfixe [LP].
//
// ⚠️ Ne clique pas sur les pubs affichées : ce sont de vraies annonces.

import '../main.dart' show kAdsTestMode;
import '../services/stats_service.dart';
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

// ═══════════════════════════════════════════════════════════════════════
//  IDs LevelPlay (Setup → Ad units). Vérifie-les avec le bouton « copier »
//  du tableau de bord : 0/O et l/1 se confondent facilement.
// ═══════════════════════════════════════════════════════════════════════
class LevelPlayIds {
  // App Keys (Apps → sous le nom de l'app)
  static const String appKeyAndroid = '291e2b075';
  static const String appKeyIos = '291e23d65';

  // Blocs Android
  static const String bannerAndroid = 'hb8fq36421way9sk';
  static const String interstitialAndroid = 'leyqcxr7ih0xdzcl';
  static const String rewardedAndroid = 'qm0l9w8c58qkhvbu';
  static const String nativeAndroid = '1eg5uaoepu45f3u2';

  // Blocs iOS. Seule la bannière existe : l'interstitiel et la vidéo ne sont
  // pas utilisés pour l'instant (voir kInterstitielActif dans ad_service.dart).
  static const String bannerIos = 'bm6pea7anhezhqxo'; // Banner_iOS
  static const String interstitialIos = '';
  static const String rewardedIos = '';

  static String get appKey => Platform.isIOS ? appKeyIos : appKeyAndroid;
  static String get banner => Platform.isIOS ? bannerIos : bannerAndroid;
  static String get interstitial =>
      Platform.isIOS ? interstitialIos : interstitialAndroid;
  static String get rewarded => Platform.isIOS ? rewardedIos : rewardedAndroid;
}

/// Log commun : terminal (`flutter run`) + console de l'écran de test.
typedef LpLogger = void Function(String message);

void _lpPrint(String message) => debugPrint('[LP] $message');

// ═══════════════════════════════════════════════════════════════════════
//  INITIALISATION (une seule fois par lancement de l'app)
// ═══════════════════════════════════════════════════════════════════════
class LevelPlayService with LevelPlayInitListener {
  LevelPlayService._();
  static final LevelPlayService instance = LevelPlayService._();

  Completer<bool>? _init;
  final Stopwatch _sw = Stopwatch(); // durée du démarrage (PUBS_V1)

  // iOS : LevelPlay démarre APRÈS la réponse à « Autoriser le suivi ? », sinon
  // la première session est toujours traitée comme non personnalisée.
  final Completer<void> _att = Completer<void>();

  /// À appeler une fois la question de suivi Apple réglée (réponse ou erreur).
  void trackingAnswered() {
    if (!_att.isCompleted) _att.complete();
  }

  LpLogger _log = _lpPrint;

  bool get isReady => _init?.isCompleted == true && _ready;
  bool _ready = false;

  /// Lance l'init si besoin et attend le résultat (true = OK).
  Future<bool> ensureInit({LpLogger? log}) {
    if (log != null) _log = log;
    final existing = _init;
    if (existing != null) return existing.future;

    final completer = Completer<bool>();
    _init = completer;
    _log('Init LevelPlay (appKey ${LevelPlayIds.appKey})…');

    () async {
      if (Platform.isIOS) await _att.future;
      _sw
        ..reset()
        ..start();
      try {
        // Logs détaillés des adaptateurs + vérification de l'intégration
        // (résultat dans logcat, tag « IronSource »).
        if (kAdsTestMode) { // NATIVE_PRELOAD_V4 : ralentit l'init en production
          await LevelPlay.setAdaptersDebug(true);
          LevelPlay.validateIntegration();
        }

        final request = LevelPlayInitRequest.builder(LevelPlayIds.appKey).build();
        await LevelPlay.init(initRequest: request, initListener: this);
      } on PlatformException catch (e) {
        _log('❌ Init : PlatformException $e');
        StatsService.ad('init_fail', 'sdk', error: e);
        _finish(false);
      }
    }();

    return completer.future;
  }

  void _finish(bool ok) {
    final c = _init;
    if (c == null || c.isCompleted) return;
    _ready = ok;
    c.complete(ok);
    // En cas d'échec, on autorise un nouvel essai.
    if (!ok) _init = null;
  }

  @override
  void onInitSuccess(LevelPlayConfiguration configuration) {
    _log('✅ Init réussie');
    StatsService.ad('init_ok', 'sdk', extra: {'ms': _sw.elapsedMilliseconds});
    _finish(true);
  }

  @override
  void onInitFailed(LevelPlayInitError error) {
    _log('❌ Init échouée : $error');
    StatsService.ad('init_fail', 'sdk', error: error);
    _finish(false);
  }
}

// ═══════════════════════════════════════════════════════════════════════
//  LISTENERS (séparés : les signatures diffèrent entre formats)
// ═══════════════════════════════════════════════════════════════════════
class _InterstitialListener with LevelPlayInterstitialAdListener {
  _InterstitialListener(this.log, this.onReadyChanged);
  final LpLogger log;
  final ValueChanged<bool> onReadyChanged;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    log('✅ Interstitiel chargé : $adInfo');
    onReadyChanged(true);
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    log('❌ Interstitiel échec de chargement : $error');
    onReadyChanged(false);
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => log('👁 Interstitiel affiché');

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    log('❌ Interstitiel échec d\'affichage : $error');
    onReadyChanged(false);
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => log('Interstitiel cliqué');

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) {
    log('Interstitiel fermé');
    onReadyChanged(false);
  }

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) =>
      log('Interstitiel infos mises à jour : $adInfo');
}

class _RewardedListener with LevelPlayRewardedAdListener {
  _RewardedListener(this.log, this.onReadyChanged, this.onReward);
  final LpLogger log;
  final ValueChanged<bool> onReadyChanged;
  final ValueChanged<LevelPlayReward> onReward;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    log('✅ Récompensée chargée : $adInfo');
    onReadyChanged(true);
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    log('❌ Récompensée échec de chargement : $error');
    onReadyChanged(false);
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => log('👁 Récompensée affichée');

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    log('❌ Récompensée échec d\'affichage : $error');
    onReadyChanged(false);
  }

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) {
    log('🎁 Récompense obtenue : $reward');
    onReward(reward);
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => log('Récompensée cliquée');

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) {
    log('Récompensée fermée');
    onReadyChanged(false);
  }

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) =>
      log('Récompensée infos mises à jour : $adInfo');
}

class _BannerListener with LevelPlayBannerAdViewListener {
  _BannerListener(this.log, this.onLoadedChanged);
  final LpLogger log;
  final ValueChanged<bool> onLoadedChanged;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    log('✅ Bannière chargée : $adInfo');
    onLoadedChanged(true);
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    log('❌ Bannière échec de chargement : $error');
    onLoadedChanged(false);
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) => log('👁 Bannière affichée');

  @override
  void onAdDisplayFailed(LevelPlayAdInfo adInfo, LevelPlayAdError error) =>
      log('❌ Bannière échec d\'affichage : $error');

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => log('Bannière cliquée');

  @override
  void onAdExpanded(LevelPlayAdInfo adInfo) => log('Bannière agrandie');

  @override
  void onAdCollapsed(LevelPlayAdInfo adInfo) => log('Bannière réduite');

  @override
  void onAdLeftApplication(LevelPlayAdInfo adInfo) =>
      log('Bannière : sortie de l\'app');
}

// ═══════════════════════════════════════════════════════════════════════
//  ÉCRAN
// ═══════════════════════════════════════════════════════════════════════
class LevelPlayTestScreen extends StatefulWidget {
  const LevelPlayTestScreen({super.key});

  @override
  State<LevelPlayTestScreen> createState() => _LevelPlayTestScreenState();
}

class _LevelPlayTestScreenState extends State<LevelPlayTestScreen> {
  final List<String> _logs = [];

  bool? _initOk; // null = en cours
  bool _interReady = false;
  bool _rewardedReady = false;
  bool _bannerLoaded = false;
  bool _showBanner = false;

  late final LevelPlayInterstitialAd _interstitial =
      LevelPlayInterstitialAd(adUnitId: LevelPlayIds.interstitial);
  late final LevelPlayRewardedAd _rewarded =
      LevelPlayRewardedAd(adUnitId: LevelPlayIds.rewarded);

  GlobalKey<LevelPlayBannerAdViewState> _bannerKey =
      GlobalKey<LevelPlayBannerAdViewState>();
  late final _BannerListener _bannerListener =
      _BannerListener(_log, (v) => _set(() => _bannerLoaded = v));

  @override
  void initState() {
    super.initState();
    _interstitial.setListener(
      _InterstitialListener(_log, (v) => _set(() => _interReady = v)),
    );
    _rewarded.setListener(
      _RewardedListener(
        _log,
        (v) => _set(() => _rewardedReady = v),
        _showRewardDialog,
      ),
    );
    // Après la première frame : setState n'est pas permis dans initState.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startInit());
  }

  @override
  void dispose() {
    _bannerKey.currentState?.destroy();
    super.dispose();
  }

  void _set(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  void _log(String message) {
    _lpPrint(message);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final time = '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
    _set(() => _logs.insert(0, '$time  $message'));
  }

  Future<void> _startInit() async {
    _set(() => _initOk = null);
    final ok = await LevelPlayService.instance.ensureInit(log: _log);
    _set(() => _initOk = ok);
  }

  // ── Actions ──
  void _loadBanner() {
    if (!_showBanner) {
      // Le widget doit exister avant de charger : on l'affiche puis on charge.
      _set(() => _showBanner = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _log('Chargement bannière…');
        _bannerKey.currentState?.loadAd();
      });
      return;
    }
    _log('Chargement bannière…');
    _bannerKey.currentState?.loadAd();
  }

  void _destroyBanner() {
    _bannerKey.currentState?.destroy();
    _set(() {
      _showBanner = false;
      _bannerLoaded = false;
      _bannerKey = GlobalKey<LevelPlayBannerAdViewState>();
    });
    _log('Bannière détruite');
  }

  void _loadInterstitial() {
    _log('Chargement interstitiel…');
    _interstitial.loadAd();
  }

  Future<void> _showInterstitial() async {
    if (await _interstitial.isAdReady()) {
      _interstitial.showAd(placementName: 'Default');
    } else {
      _log('Interstitiel pas prêt : charge-le d\'abord.');
    }
  }

  void _loadRewarded() {
    _log('Chargement récompensée…');
    _rewarded.loadAd();
  }

  Future<void> _showRewarded() async {
    if (await _rewarded.isAdReady()) {
      _rewarded.showAd(placementName: 'Default');
    } else {
      _log('Récompensée pas prête : charge-la d\'abord.');
    }
  }

  void _showRewardDialog(LevelPlayReward reward) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Récompense reçue'),
        content: Text('$reward\n\nC\'est ici que « Voir ma chance » '
            'se débloquera dans la vraie app.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // ── UI ──
  @override
  Widget build(BuildContext context) {
    final bool ready = _initOk == true;

    return Scaffold(
      appBar: AppBar(title: const Text('Test LevelPlay')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _StatusTile(
                    label: 'Initialisation',
                    state: _initOk == null
                        ? _Status.loading
                        : (_initOk! ? _Status.ok : _Status.error),
                    trailing: _initOk == false
                        ? TextButton(
                            onPressed: _startInit,
                            child: const Text('Réessayer'),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _Section(
                    title: 'Bannière',
                    status: _bannerLoaded ? _Status.ok : _Status.idle,
                    actions: [
                      _Action('Charger', ready ? _loadBanner : null),
                      _Action('Détruire', _showBanner ? _destroyBanner : null),
                    ],
                    child: _showBanner
                        ? Center(
                            child: SizedBox(
                              width: LevelPlayAdSize.BANNER.width.toDouble(),
                              height: LevelPlayAdSize.BANNER.height.toDouble(),
                              child: LevelPlayBannerAdView(
                                key: _bannerKey,
                                adUnitId: LevelPlayIds.banner,
                                adSize: LevelPlayAdSize.BANNER,
                                listener: _bannerListener,
                                placementName: 'DefaultBanner',
                              ),
                            ),
                          )
                        : null,
                  ),
                  _Section(
                    title: 'Interstitiel',
                    status: _interReady ? _Status.ok : _Status.idle,
                    actions: [
                      _Action('Charger', ready ? _loadInterstitial : null),
                      _Action('Afficher', _interReady ? _showInterstitial : null),
                    ],
                  ),
                  _Section(
                    title: 'Récompensée',
                    status: _rewardedReady ? _Status.ok : _Status.idle,
                    actions: [
                      _Action('Charger', ready ? _loadRewarded : null),
                      _Action('Afficher', _rewardedReady ? _showRewarded : null),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Natif : sera testé à l\'étape suivante (mise en page '
                      'propre à LevelPlay).',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
                ],
              ),
            ),
            // ── Console ──
            Container(
              height: 220,
              width: double.infinity,
              color: const Color(0xFF14183A),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
                    child: Row(
                      children: [
                        const Text(
                          'Journal',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => _set(_logs.clear),
                          child: const Text('Effacer'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      itemCount: _logs.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: SelectableText(
                          _logs[i],
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Petits widgets d'affichage ──
enum _Status { idle, loading, ok, error }

class _Action {
  const _Action(this.label, this.onPressed);
  final String label;
  final VoidCallback? onPressed;
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.label, required this.state, this.trailing});
  final String label;
  final _Status state;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String text) = switch (state) {
      _Status.loading => (Icons.hourglass_top_rounded, Colors.orange, 'En cours…'),
      _Status.ok => (Icons.check_circle_rounded, Colors.green, 'OK'),
      _Status.error => (Icons.error_rounded, Colors.red, 'Échec'),
      _Status.idle => (Icons.radio_button_unchecked, Colors.grey, '—'),
    };
    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Text('$label : $text',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.status,
    required this.actions,
    this.child,
  });

  final String title;
  final _Status status;
  final List<_Action> actions;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StatusTile(
              label: title,
              state: status == _Status.ok ? _Status.ok : _Status.idle,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final a in actions)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton(
                        onPressed: a.onPressed,
                        child: Text(a.label),
                      ),
                    ),
                  ),
              ],
            ),
            if (child != null) ...[
              const SizedBox(height: 12),
              child!,
            ],
          ],
        ),
      ),
    );
  }
}