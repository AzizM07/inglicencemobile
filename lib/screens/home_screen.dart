// home_screen.dart — Accueil « Z1 · bas simple » (maquette validée le 18/12/2026).
//
// HOME_Z1_V1
//
// Structure (tout défile, aucun débordement sur petit écran) :
//   1. En-tête lavande + vague blanche : Score A en grand, licence, étapes.
//   2. Deux grandes cartes : Score A (lavande) · Score E (pêche).
//   3. Grande carte verte « Voir ma chance » (vidéo récompensée).
//   4. Pub native : AUCUN espace tant qu'elle n'est pas chargée, puis le bloc
//      s'ouvre en douceur (voir widgets/lp_native_ad.dart).
//   5. « Explorer » : Les écoles · Les admis · Concours (liste blanche simple).
//
// INTERSTITIEL : « Les écoles » et « Les admis » comptent comme UNE action
// chacune, au retour de l'écran (InterstitialAdService.registerAction).
// RÉCOMPENSÉ : la carte « Voir ma chance » (vidéo courte Meta via LevelPlay).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import '../widgets/lp_native_ad.dart';
import '../services/ad_service.dart';
import '../services/score_a_store.dart';
import '../services/licence_store.dart';
import 'levelplay_test_screen.dart' show LevelPlayService;
import 'admis_screen.dart';
import 'ecoles_screen.dart';
import 'chance_screen.dart';
import '../services/stats_service.dart';

// ── Palette de la maquette ───────────────────────────────────────────────
const Color _kBg = Color(0xFFF8F9FD);
const Color _kLav = Color(0xFF6F86FF); // en-tête + carte Score A
const Color _kLavSoft = Color(0xFFE3E8FF);
const Color _kPeach = Color(0xFFFFA38F); // carte Score E
const Color _kPeachSoft = Color(0xFFFFF0EC);
const Color _kMint = Color(0xFF3DBE8B); // carte Voir ma chance
const Color _kMintDark = Color(0xFF2A9E72);
const Color _kMintBar = Color(0xFF7FF0C3);
const Color _kInk = Color(0xFF1E2340);
const Color _kMuted = Color(0xFF6A7090);
const Color _kLine = Color(0xFFF0F1F6);
const Color _kChevron = Color(0xFFB4B9CC);

TextStyle _u(double size, FontWeight w, Color c,
        {double? height, double spacing = 0}) =>
    GoogleFonts.urbanist(
      fontSize: size,
      fontWeight: w,
      color: c,
      height: height,
      letterSpacing: spacing,
    );

String _fmt(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

class HomeScreen extends StatelessWidget {
  /// [onNavigate] : 1 = Score A, 2 = Score E (index des onglets du RootShell)
  const HomeScreen({super.key, required this.onNavigate});

  final void Function(int tabIndex) onNavigate;

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Icônes blanches sur l'en-tête lavande.
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: _kBg,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: 16 + bottom),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ValueListenableBuilder<ScoreASnapshot?>(
                valueListenable: ScoreAStore.current,
                builder: (context, snap, _) {
                  return ValueListenableBuilder<LicenceSnapshot?>(
                    valueListenable: LicenceStore.current,
                    builder: (context, lic, _) {
                      final String? licLabel =
                          (lic != null && lic.label.isNotEmpty) ? lic.label : null;
                      final bool hasLic = licLabel != null;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Header(scoreA: snap?.total, licence: licLabel),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 136,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _StepCard(
                                          color: _kLav,
                                          soft: _kLavSoft,
                                          step: 'ÉTAPE 1',
                                          title: 'Score A',
                                          value: snap == null ? 'À calculer' : _fmt(snap.total),
                                          foot: snap == null ? 'Commencer' : 'Calculé · Modifier',
                                          onTap: () => onNavigate(1),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _StepCard(
                                          color: _kPeach,
                                          soft: _kPeachSoft,
                                          step: 'ÉTAPE 2',
                                          title: 'Score E',
                                          value: hasLic ? 'Mes écoles' : 'À calculer',
                                          foot: hasLic ? 'Licence choisie · Modifier' : 'Choisis ta licence',
                                          onTap: () => onNavigate(2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const _ChanceCard(),
                                // ▼ Pub native : 0 px tant qu'elle n'est pas
                                // chargée, puis le bloc s'ouvre (12 px au-dessus).
                                const LpNativeAdView(
                                  height: 120,
                                  template: LevelPlayTemplateType.SMALL,
                                  radius: 20,
                                  topSpacing: 12,
                                ),
                                const SizedBox(height: 18),
                                Padding(
                                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                                  child: Text('Explorer', style: _u(13, FontWeight.w700, _kMuted)),
                                ),
                                _ExploreList(onSoon: () => _showSoon(context)),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showSoon(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Concours indépendant',
                  textAlign: TextAlign.center,
                  style: _u(19, FontWeight.w800, _kInk)),
              const SizedBox(height: 8),
              Text('Cette partie arrive bientôt.',
                  textAlign: TextAlign.center,
                  style: _u(14, FontWeight.w500, _kMuted)),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kLav,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('OK', style: _u(15, FontWeight.w800, Colors.white)),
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
//  EN-TÊTE LAVANDE + VAGUE
// ─────────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  const _Header({required this.scoreA, required this.licence});

  final double? scoreA;
  final String? licence;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top;
    final now = DateTime.now();
    final int session = now.month >= 9 ? now.year + 1 : now.year;
    final int done = (scoreA != null ? 1 : 0) + (licence != null ? 1 : 0);

    final String pill = licence != null
        ? 'Licence : $licence'
        : (scoreA != null ? 'Prochaine étape : choisis ta licence' : 'Commence par ton Score A');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRect(
          child: ColoredBox(
            color: _kLav,
            child: Stack(
              children: [
                // Cercles très légers (profondeur, sans charger).
                Positioned(right: -60, top: -70, child: _ring(220, 28)),
                Positioned(right: 70, top: 120 + top, child: _ring(90, 16)),
                Padding(
                  padding: EdgeInsets.fromLTRB(18, top + 14, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            'assets/images/logo2.png',
                            width: 44,
                            height: 44,
                            // si l'image manque : on retombe sur le carré « IL »
                            errorBuilder: (_, __, ___) => Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text('IL', style: _u(14, FontWeight.w800, Colors.white)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Ing-Licence', style: _u(17, FontWeight.w800, Colors.white, height: 1.1)),
                                Text('Bienvenue', style: _u(12, FontWeight.w600, _kLavSoft)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text('Session $session', style: _u(11, FontWeight.w700, Colors.white)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Ton Score A', style: _u(12, FontWeight.w700, _kLavSoft)),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    scoreA == null ? '—' : _fmt(scoreA!),
                                    style: _u(48, FontWeight.w800, Colors.white, height: 1, spacing: -1.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text.rich(TextSpan(children: [
                                TextSpan(text: '$done', style: _u(24, FontWeight.w800, Colors.white)),
                                TextSpan(text: ' / 3', style: _u(14, FontWeight.w700, _kLavSoft)),
                              ])),
                              Text('étapes faites', style: _u(11, FontWeight.w600, _kLavSoft)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(pill,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _u(11.5, FontWeight.w700, Colors.white)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          height: 7,
                          child: Stack(
                            children: [
                              Container(color: Colors.white.withOpacity(0.25)),
                              FractionallySizedBox(
                                widthFactor: done == 0 ? 0.04 : done / 3,
                                child: Container(color: _kMintBar),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 26,
          child: CustomPaint(painter: _WavePainter(_kLav)),
        ),
      ],
    );
  }

  Widget _ring(double size, double width) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.08), width: width),
        ),
      );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final k = size.height / 26;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, 8 * k)
      ..cubicTo(w * 0.846, 30 * k, w * 0.667, 30 * k, w * 0.5, 16 * k)
      ..cubicTo(w * 0.333, 2 * k, w * 0.154, 2 * k, 0, 22 * k)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────
//  CARTES SCORE A / SCORE E
// ─────────────────────────────────────────────────────────────────────────
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.color,
    required this.soft,
    required this.step,
    required this.title,
    required this.value,
    required this.foot,
    required this.onTap,
  });

  final Color color;
  final Color soft;
  final String step;
  final String title;
  final String value;
  final String foot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: color.withOpacity(0.30), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(step, style: _u(10, FontWeight.w800, soft, spacing: 1)),
                    ),
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.25),
                        shape: BoxShape.circle,
                      ),
                      child: Text('›', style: _u(17, FontWeight.w800, Colors.white, height: 1.05)),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _u(19, FontWeight.w800, Colors.white)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: _u(30, FontWeight.w800, Colors.white, height: 1.05, spacing: -0.8)),
                    ),
                  ],
                ),
                Text(foot,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _u(11.5, FontWeight.w700, soft)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  « VOIR MA CHANCE » — récompensé (Meta via Unity LevelPlay)
// ─────────────────────────────────────────────────────────────────────────
//
// Opt-in : l'utilisateur regarde une courte vidéo pour ouvrir « Voir ma
// chance ». Précharge et recharge automatiquement. Le simulateur s'ouvre
// APRÈS la fermeture de la vidéo, seulement si la récompense est obtenue.
// Sans IDs de pub (ex. iOS), la carte ouvre directement le simulateur.
class _ChanceCard extends StatefulWidget {
  const _ChanceCard();

  @override
  State<_ChanceCard> createState() => _ChanceCardState();
}

class _ChanceCardState extends State<_ChanceCard> {
  LevelPlayRewardedAd? _ad;
  bool _ready = false;
  bool _loading = false;
  bool _failed = false;
  bool _rewarded = false;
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
          logAdLoaded('Récompensé', host: 'app:/home');
          if (mounted) {
            setState(() {
              _ready = true;
              _failed = false;
            });
          }
        },
        onLoadFailed: _onLoadFailed,
        onRewarded: () {
          _rewarded = true;
          StatsService.ad('reward', 'rewarded', host: 'app:/home'); // STATS_V1
          StatsService.act('reward_unlock');
        },
        onClosed: () {
          if (mounted) setState(() => _ready = false);
          final bool earned = _rewarded;
          _rewarded = false;
          _load(); // précharge la prochaine
          if (earned) _openChance();
        },
      ));
    StatsService.ad('request', 'rewarded', host: 'app:/home'); // STATS_V1
    StatsService.ad('request', 'rewarded'); // STATS_V1
    _ad!.loadAd();
  }

  void _onLoadFailed(Object error) {
    _loading = false;
    _ready = false;
    logAdError('Récompensé', error, host: 'app:/home');
    if (mounted) setState(() => _failed = true);
    if (_retries < _maxRetries) {
      _retries++;
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) _load();
      });
    }
  }

  void _openChance() {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: 'app:/chance'), builder: (_) => const ChanceScreen()));
  }

  Future<void> _onTap() async {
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
    _load();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('La vidéo n\'est pas encore prête, réessaie dans un instant.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String button = !AdIds.enabled || _ready
        ? 'Voir ›'
        : (_failed ? 'Réessayer' : 'Chargement…');
    final String sub = AdIds.enabled
        ? 'Courte vidéo, puis ton classement école par école'
        : 'Ton classement école par école';

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: _kMint.withOpacity(0.30), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Material(
        color: _kMint,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: _onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ÉTAPE 3 · PROCHAINE', style: _u(10, FontWeight.w800, const Color(0xFFE3FFF2), spacing: 1)),
                      const SizedBox(height: 3),
                      Text('Voir ma chance', style: _u(21, FontWeight.w800, Colors.white)),
                      const SizedBox(height: 2),
                      Text(sub, style: _u(12, FontWeight.w600, const Color(0xFFE3FFF2))),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(button, style: _u(13, FontWeight.w800, _kMintDark)),
                ),
              ],
            ),
          ),
        ),
      ),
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
  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'rewarded', host: 'app:/home'); // STATS_V1

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) => onClosed();

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) => onRewarded();

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'rewarded', host: 'app:/home'); // STATS_V1

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) => onClosed();

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}
}

// ─────────────────────────────────────────────────────────────────────────
//  EXPLORER — liste blanche simple
// ─────────────────────────────────────────────────────────────────────────
class _ExploreList extends StatelessWidget {
  const _ExploreList({required this.onSoon});

  final VoidCallback onSoon;

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) {
      // Action comptée au RETOUR : la pub n'apparaît jamais pendant la navigation.
      Navigator.of(context)
          .push(MaterialPageRoute(settings: RouteSettings(name: StatsService.nameOf(screen)), builder: (_) => screen))
          .then((_) => InterstitialAdService.registerAction());
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x0D1E2340), blurRadius: 12, offset: Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.white,
          child: Column(
            children: [
              _ExploreRow(
                title: 'Les écoles',
                subtitle: 'Seuils, villes et spécialités',
                trailing: '27',
                onTap: () => open(const EcolesScreen()),
              ),
              const Divider(height: 1, thickness: 1, color: _kLine),
              _ExploreRow(
                title: 'Les admis',
                subtitle: 'Listes officielles',
                onTap: () => open(const AdmisScreen()),
              ),
              const Divider(height: 1, thickness: 1, color: _kLine),
              _ExploreRow(
                title: 'Concours indépendant',
                subtitle: 'Bientôt disponible',
                dimmed: true,
                onTap: onSoon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExploreRow extends StatelessWidget {
  const _ExploreRow({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.dimmed = false,
  });

  final String title;
  final String subtitle;
  final String? trailing;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: dimmed ? 0.5 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _u(16, FontWeight.w700, _kInk)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: _u(13, FontWeight.w500, _kMuted)),
                  ],
                ),
              ),
              if (trailing != null) ...[
                Text(trailing!, style: _u(13, FontWeight.w700, _kMuted)),
                const SizedBox(width: 8),
              ],
              if (!dimmed) Text('›', style: _u(22, FontWeight.w600, _kChevron, height: 1)),
            ],
          ),
        ),
      ),
    );
  }
}
