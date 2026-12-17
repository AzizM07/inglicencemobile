// home_screen.dart — Accueil « v2 » (style de la proposition du design).
//
// Structure :
//   header (inchangé : Score A / Licence + confettis)
//   ─ bloc bleu « Étape 1 sur 2 » (guide Score A → Score E)
//   ─ 4 petites cartes : Les admis · Les écoles · Voir ma chance · Concours
//   ─ UN natif compact « Sponsorisé » (Meta via LevelPlay)
//   ─ (la bannière 320x50 est fixe en bas, posée par RootShell dans main.dart)
//
// Tout est dans un scroll : aucun débordement sur petit écran.
//
// INTERSTITIEL : « Les admis » et « Les écoles » comptent comme UNE action
// chacune, au retour de l'écran (InterstitialAdService.registerAction).
// La pub s'affiche toutes les 4 actions (voir ad_service.dart).
//
// RÉCOMPENSÉ : la carte « Voir ma chance » (vidéo courte Meta via LevelPlay).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import '../theme/app_theme.dart';
import '../widgets/app_background.dart';
import '../widgets/app_header.dart';
import '../widgets/lp_native_ad.dart';
import '../services/ad_service.dart';
import '../services/score_a_store.dart';
import '../services/licence_store.dart';
import 'levelplay_test_screen.dart' show LevelPlayService;
import 'admis_screen.dart';
import 'ecoles_screen.dart';
import 'chance_screen.dart';

const Color _kCoral = Color(0xFFFF6B5B);
const Color _kMuted = Color(0xFF8A90A8);

class HomeScreen extends StatelessWidget {
  /// [onNavigate] : 1 = Score A, 2 = Score E (index des onglets du RootShell)
  const HomeScreen({super.key, required this.onNavigate});

  final void Function(int tabIndex) onNavigate;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return AppBackground(
      child: Column(
        children: [
          _header(context),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HeroCard(onNavigate: onNavigate),
                      const SizedBox(height: 12),
                      _tileRow(
                        _MiniTile(
                          icon: Icons.groups_rounded,
                          tint: const Color(0xFFE0F2FE),
                          title: 'Les admis',
                          subtitle: 'Derniers admis',
                          // Action comptée au RETOUR de l'écran : la pub
                          // n'apparaît jamais pendant la navigation.
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(
                                  builder: (_) => const AdmisScreen()))
                              .then((_) =>
                                  InterstitialAdService.registerAction()),
                        ),
                        _MiniTile(
                          icon: Icons.account_balance_rounded,
                          tint: const Color(0xFFDCFCE7),
                          title: 'Les écoles',
                          subtitle: 'Fiches et formules',
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(
                                  builder: (_) => const EcolesScreen()))
                              .then((_) =>
                                  InterstitialAdService.registerAction()),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _tileRow(
                        const _RewardedTile(),
                        _MiniTile(
                          icon: Icons.emoji_events_rounded,
                          tint: const Color(0xFFF1F5F9),
                          title: 'Concours',
                          subtitle: 'Bientôt',
                          badge: const _SmallBadge(
                              label: 'bientôt', color: _kMuted),
                          onTap: () => _showSoon(context),
                        ),
                      ),
                      // ▼ Natif compact « Sponsorisé » (Meta). Se referme tout
                      // seul si aucune pub n'est disponible.
                      const LpNativeAdView(
                        height: 120,
                        template: LevelPlayTemplateType.SMALL,
                        radius: 16,
                        topSpacing: 12,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Deux cartes côte à côte, de même hauteur.
  Widget _tileRow(Widget left, Widget right) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      ),
    );
  }

  void _showSoon(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FD),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.lock_rounded,
                    size: 26, color: AppColors.blue),
              ),
              const SizedBox(height: 16),
              const Text(
                'Concours indépendant',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Cette fonctionnalité arrive bientôt.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.gray),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── HEADER : logo + titre / Score A (gauche) · Licence (droite) ──────────
  Widget _header(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Échelle basée sur la hauteur d'écran (812 = iPhone standard).
    final double refHeight = mq.orientation == Orientation.landscape ? 400 : 812;
    final double scale = (mq.size.height / refHeight).clamp(0.62, 1.0);

    return ValueListenableBuilder<ScoreASnapshot?>(
      valueListenable: ScoreAStore.current,
      builder: (context, snap, _) {
        final double? scoreA = snap?.total;
        final header = AppHeader(
          // 0 / 0 = aucune hauteur minimale : le header épouse son contenu.
          heightFactor: 0,
          minHeight: 0,
          radius: 40, // très arrondi (24 par défaut)
          topPadding: 4, // juste sous la barre de statut (était 22)
          bottomPadding: 18,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Ligne 1 : logo + titre, centrés.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/images/logo2.png',
                    height: 30 * scale,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                  SizedBox(width: 10 * scale),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Calculez votre score',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24 * scale,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12 * scale),
              // Ligne 2 : deux colonnes (Score A à gauche, Licence à droite),
              // OU le sous-titre tant qu'aucune des deux valeurs n'existe.
              // On écoute la licence en plus du score : le header se met à jour
              // tout seul dès qu'une licence est choisie sur l'écran Score E.
              ValueListenableBuilder<LicenceSnapshot?>(
                valueListenable: LicenceStore.current,
                builder: (context, lic, __) {
                  if (scoreA == null && lic == null) {
                    return _heroSubtitle(scale);
                  }
                  return _heroRow(scoreA, lic, scale);
                },
              ),
            ],
          ),
        );

        // Confettis rejoués automatiquement toutes les 5 s tant qu'un Score A
        // existe. IgnorePointer (dans _HeaderConfetti) : ne bloque aucun toucher.
        return Stack(
          children: [
            header,
            if (scoreA != null) _HeaderConfetti(scoreA: scoreA),
          ],
        );
      },
    );
  }

  /// Deux colonnes du header :
  ///  • GAUCHE  : « Votre Score A : » + le score en grand (l'un au-dessus
  ///              de l'autre) ;
  ///  • DROITE  : « Licence : » + la licence (RTL), sur 2 lignes max.
  /// Un fin séparateur vertical sépare les deux.
  Widget _heroRow(double? scoreA, LicenceSnapshot? lic, double scale) {
    final String licLabel =
        (lic != null && lic.label.isNotEmpty) ? lic.label : 'Non choisie';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Score A (gauche) ──
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Votre Score A :',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14 * scale,
                    fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 5 * scale),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  scoreA != null ? _fmt(scoreA) : '—',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32 * scale,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1.5,
                    height: 1.05,
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Séparateur vertical ──
        Container(
          width: 1,
          height: 44 * scale,
          margin: EdgeInsets.symmetric(horizontal: 12 * scale),
          color: Colors.white.withOpacity(0.28),
        ),

        // ── Licence (droite) ──
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Licence :',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14 * scale,
                    fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 7 * scale),
              Text(
                licLabel,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: (lic != null && lic.label.isNotEmpty)
                      ? Colors.white
                      : Colors.white70,
                  fontSize: 16 * scale,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Sous-titre (affiché tant qu'aucun score NI licence n'est renseigné).
  Widget _heroSubtitle(double scale) {
    return Text(
      'Score A, Score E et les 27 écoles d\'ingénieurs à votre portée.',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white,
        fontSize: 14.5 * scale,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  /// Formate un nombre à la française (156.4 -> "156,40").
  static String _fmt(double v) => v.toStringAsFixed(2).replaceAll('.', ',');
}

// ─────────────────────────────────────────────────────────────────────────
//  CONFETTIS DU HEADER (rejoués en boucle toutes les 5 s)
// ─────────────────────────────────────────────────────────────────────────

/// Confettis rejoués en boucle toutes les 5 secondes tant qu'un Score A existe.
/// L'asset Lottie est chargé UNE seule fois : on pilote la lecture via un
/// AnimationController relancé par un Timer.periodic (pas de re-montage du
/// widget, donc pas de flash). Timer et controller sont libérés au dispose.
class _HeaderConfetti extends StatefulWidget {
  const _HeaderConfetti({required this.scoreA});

  final double scoreA;

  @override
  State<_HeaderConfetti> createState() => _HeaderConfettiState();
}

class _HeaderConfettiState extends State<_HeaderConfetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  static const Duration _interval = Duration(seconds: 5); // ← rythme

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _timer = Timer.periodic(_interval, (_) => _play());
  }

  /// Relance l'animation depuis le début.
  void _play() {
    if (!mounted) return;
    _controller
      ..reset()
      ..forward();
  }

  @override
  void didUpdateWidget(covariant _HeaderConfetti old) {
    super.didUpdateWidget(old);
    // Nouveau score calculé -> relance immédiate (sans attendre le prochain tick).
    if (old.scoreA != widget.scoreA) _play();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: ClipRRect(
          // Suit les coins arrondis du header (radius: 40).
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(40)),
          child: Lottie.asset(
            'assets/lottie/confetti.json',
            controller: _controller,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            onLoaded: (composition) {
              // Cale la durée du controller sur celle de l'animation,
              // puis joue une première fois immédiatement.
              _controller.duration = composition.duration;
              _controller.forward();
            },
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────
//  BRIQUES DE L'ACCUEIL V2
// ─────────────────────────────────────────────────────────────────────────

/// Bloc bleu qui guide : Score A puis Score E.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.onNavigate});

  final void Function(int tabIndex) onNavigate;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ScoreASnapshot?>(
      valueListenable: ScoreAStore.current,
      builder: (context, snap, _) {
        final bool hasScoreA = snap != null;
        final String step = hasScoreA ? 'Étape 2 sur 2' : 'Étape 1 sur 2';
        final String title = hasScoreA
            ? 'Ton Score A est prêt.\nCalcule maintenant ton Score E'
            : 'Calcule ton Score A\npuis ton Score E';
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.blue,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                step,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HeroButton(
                    label: hasScoreA ? 'Score E' : 'Commencer',
                    filled: true,
                    onTap: () => onNavigate(hasScoreA ? 2 : 1),
                  ),
                  _HeroButton(
                    label: hasScoreA ? 'Score A' : 'Score E',
                    filled: false,
                    onTap: () => onNavigate(hasScoreA ? 1 : 2),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    required this.label,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? Colors.white : Colors.white.withOpacity(0.18),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: filled ? AppColors.blue : Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// Petite pastille (« PUB vidéo », « bientôt »…).
class _SmallBadge extends StatelessWidget {
  const _SmallBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Petite carte : pastille d'icône colorée + titre + sous-titre.
class _MiniTile extends StatelessWidget {
  const _MiniTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 19, color: AppColors.blue),
                  ),
                  if (badge != null) badge!,
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.gray,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  RÉCOMPENSÉ — « Voir ma chance » (Meta via Unity LevelPlay)
// ─────────────────────────────────────────────────────────────────────────

/// Opt-in : l'utilisateur choisit de regarder une vidéo pour ouvrir « Voir ma
/// chance ». Aucune interruption. Précharge et recharge automatiquement.
/// Le simulateur s'ouvre APRÈS la fermeture de la vidéo, et seulement si la
/// récompense a été obtenue. Sans IDs de pub (ex. iOS pour l'instant), la
/// carte ouvre directement le simulateur.
class _RewardedTile extends StatefulWidget {
  const _RewardedTile();

  @override
  State<_RewardedTile> createState() => _RewardedTileState();
}

class _RewardedTileState extends State<_RewardedTile> {
  LevelPlayRewardedAd? _ad;
  bool _ready = false;
  bool _loading = false;
  bool _failed = false; // dernier chargement échoué
  bool _rewarded = false; // récompense obtenue pendant cette vidéo
  int _retries = 0;
  static const int _maxRetries = 3;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!AdIds.enabled || _loading || _ready) return;
    _loading = true;
    final bool ok = await LevelPlayService.instance.ensureInit();
    if (!mounted) return;
    if (!ok) {
      _onLoadFailed('init LevelPlay');
      return;
    }
    _ad ??= LevelPlayRewardedAd(adUnitId: AdIds.rewarded)
      ..setListener(_RewardedListener(
        onLoaded: () {
          _loading = false;
          _retries = 0;
          logAdLoaded('Récompensé');
          if (mounted) {
            setState(() {
              _ready = true;
              _failed = false;
            });
          }
        },
        onLoadFailed: _onLoadFailed,
        onRewarded: () => _rewarded = true,
        onClosed: () {
          if (mounted) setState(() => _ready = false);
          final bool earned = _rewarded;
          _rewarded = false;
          _load(); // précharge la prochaine
          if (earned) _openChance();
        },
      ));
    _ad!.loadAd();
  }

  void _onLoadFailed(Object error) {
    _loading = false;
    _ready = false;
    logAdError('Récompensé', error);
    if (mounted) setState(() => _failed = true);
    // Réessaie quelques fois (échec réseau / pas de disponibilité au
    // démarrage). L'accès reste bloqué tant qu'aucune pub n'a été vue.
    if (_retries < _maxRetries) {
      _retries++;
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) _load();
      });
    }
  }

  void _openChance() {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ChanceScreen()),
    );
  }

  Future<void> _onTap() async {
    // Pas d'IDs de pub sur cette plateforme : on ouvre directement.
    if (!AdIds.enabled) {
      _openChance();
      return;
    }
    if (_ready && _ad != null) {
      setState(() => _ready = false); // consommée ; onClosed rechargera
      try {
        _ad!.showAd(placementName: 'Default');
      } catch (e) {
        logAdError('Récompensé (affichage)', e);
        _load();
      }
      return;
    }
    // Pas de pub prête : on NE débloque PAS. On (re)lance le chargement et on
    // invite à réessayer.
    _load();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content:
              Text('La vidéo n\'est pas encore prête, réessaie dans un instant.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String label =
        _ready ? 'PUB vidéo' : (_failed ? 'Réessayer' : 'Chargement');
    return _MiniTile(
      icon: Icons.lock_open_rounded,
      tint: const Color(0xFFFEF3C7),
      title: 'Voir ma chance',
      subtitle: 'Vidéo courte',
      badge: _SmallBadge(
        label: AdIds.enabled ? label : 'Gratuit',
        color: (!AdIds.enabled || _ready) ? _kCoral : _kMuted,
      ),
      onTap: _onTap,
    );
  }
}

class _RewardedListener with LevelPlayRewardedAdListener {
  _RewardedListener({
    required this.onLoaded,
    required this.onLoadFailed,
    required this.onRewarded,
    required this.onClosed,
  });

  final VoidCallback onLoaded;
  final void Function(Object error) onLoadFailed;
  final VoidCallback onRewarded;
  final VoidCallback onClosed;

  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => onLoaded();

  @override
  void onAdLoadFailed(LevelPlayAdError error) => onLoadFailed(error);

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) =>
      onClosed();

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) =>
      onRewarded();

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) => onClosed();

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}
}
