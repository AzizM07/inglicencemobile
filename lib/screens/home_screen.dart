// home_screen.dart — Accueil « Z1 · bas simple » (maquette validée le 18/12/2026).
//
// HOME_Z1_V1
//
// Structure (l'en-tête et la pub restent fixes, le reste défile) :
//   1. En-tête lavande fixe : logo, session, Score A, étapes (HOME_CHEVAL_V1).
//   2. Bannière commune posée À CHEVAL sur le bord bas de l'en-tête
//      (BannerSlot, persistent_banner_ad.dart).
//   3. Deux grandes cartes : Score A (lavande) · Score E (pêche).
//   4. Grande carte verte « Voir ma chance » (ouverture directe, sans vidéo).
//   5. « Explorer » : Les écoles · Les admis · Concours (liste blanche simple).
//
// INTERSTITIEL : « Les écoles » et « Les admis » comptent comme UNE action
// chacune, au retour de l'écran (InterstitialAdService.registerAction).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/persistent_banner_ad.dart';
import '../services/ad_service.dart';
import '../services/score_a_store.dart';
import '../services/licence_store.dart';
import 'admis_screen.dart';
import 'ecoles_screen.dart';
import 'chance_screen.dart';
import '../services/stats_service.dart';

// ── Palette de la maquette ───────────────────────────────────────────────
const Color _kBg = Color(0xFFF8F9FD);
const Color _kLav = Color(0xFF6F86FF); // en-tête + carte Score A
const Color _kLavSoft = Color(0xFFE3E8FF);
const Color _kPeach = Color(0xFFFFA38F); // carte Score E
const Color _kMint = Color(0xFF3DBE8B); // carte Voir ma chance
const Color _kMintDark = Color(0xFF2A9E72);
const Color _kMintBar = Color(0xFF7FF0C3); // progression sur le lavande
const Color _kInk = Color(0xFF1E2340);
const Color _kMuted = Color(0xFF6A7090);
const Color _kLine = Color(0xFFF0F1F6);
const Color _kChevron = Color(0xFFB4B9CC);

/// Partie de la bannière qui recouvre l'en-tête (la moitié de ses 58 px).
const double _kOverlap = 29;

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
  const HomeScreen({super.key, required this.onNavigate, this.active = true});

  final void Function(int tabIndex) onNavigate;

  /// true quand l'onglet Accueil est affiché (place de la bannière).
  final bool active;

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
        child: _withTopBar(SingleChildScrollView(
          padding: EdgeInsets.only(top: 12, bottom: 16 + bottom),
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
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                                          ink: const Color(0xFF4A5FD6),
                                          icon: Icons.calculate_rounded,
                                          title: 'Score A',
                                          value: snap == null ? null : _fmt(snap.total),
                                          action: 'Calculer',
                                          onTap: () => onNavigate(1),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _StepCard(
                                          color: _kPeach,
                                          ink: const Color(0xFFC2492F),
                                          icon: Icons.school_rounded,
                                          title: 'Score E',
                                          value: hasLic ? 'Mes écoles' : null,
                                          action: 'Choisir',
                                          onTap: () => onNavigate(2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const _ChanceCard(),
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
        )),
      ),
    );
  }

  /// En-tête, puis la place de la bannière, puis le contenu qui défile dessous.
  /// above négatif : la pub remonte de la moitié de sa hauteur sur le bleu.
  /// below : écart avec les cartes Score A / Score E (clics par erreur).
  Widget _withTopBar(Widget content) => Column(
        children: [
          const _TopBar(),
          BannerSlot(active: active, above: -_kOverlap, below: 12),
          Expanded(child: content),
        ],
      );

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
//  EN-TÊTE : LOGO + SCORE (la bannière se pose sur son bord bas)
// ─────────────────────────────────────────────────────────────────────────
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top;
    final now = DateTime.now();
    final int session = now.month >= 9 ? now.year + 1 : now.year;

    return Container(
      width: double.infinity,
      // Sans pub sur la plateforme : pas de place perdue en bas du bleu.
      padding: EdgeInsets.fromLTRB(
          18, top + 10, 18, AdIds.enabled ? _kOverlap + 17 : 18),
      decoration: const BoxDecoration(
        color: _kLav,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset(
                'assets/images/logo2.png',
                width: 38,
                height: 38,
                // si l'image manque : on retombe sur le carré « IL »
                errorBuilder: (_, __, ___) => Container(
                  width: 38,
                  height: 38,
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
                    Text('Ing-Licence',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _u(18, FontWeight.w800, Colors.white, height: 1.15, spacing: -0.3)),
                    Text('Concours spécifiques',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _u(12, FontWeight.w600, _kLavSoft)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('Session $session', style: _u(11.5, FontWeight.w700, Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<ScoreASnapshot?>(
            valueListenable: ScoreAStore.current,
            builder: (context, snap, _) =>
                ValueListenableBuilder<LicenceSnapshot?>(
              valueListenable: LicenceStore.current,
              builder: (context, lic, _) => _ScoreLine(
                scoreA: snap?.total,
                hasLicence: lic != null && lic.label.isNotEmpty,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Score A, étapes faites et barre de progression, sur le fond lavande.
class _ScoreLine extends StatelessWidget {
  const _ScoreLine({required this.scoreA, required this.hasLicence});

  final double? scoreA;
  final bool hasLicence;

  @override
  Widget build(BuildContext context) {
    final int done = (scoreA != null ? 1 : 0) + (hasLicence ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ton Score A', style: _u(12.5, FontWeight.w700, _kLavSoft)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      scoreA == null ? '—' : _fmt(scoreA!),
                      style: _u(36, FontWeight.w800, Colors.white, height: 1, spacing: -1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.18),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('$done / 3 étapes',
                  style: _u(12, FontWeight.w700, Colors.white)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: done == 0 ? 0.04 : done / 3,
            minHeight: 7,
            backgroundColor: Colors.white.withOpacity(0.25),
            color: _kMintBar,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  CARTES SCORE A / SCORE E
// ─────────────────────────────────────────────────────────────────────────
/// Style « Grande icône » (CARD_ICONE_V1) : fond de couleur, grande icône
/// coupée dans le coin. Avant le calcul : bouton blanc. Après : la valeur.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.color,
    required this.ink,
    required this.icon,
    required this.title,
    required this.value,
    required this.action,
    required this.onTap,
  });

  final Color color;
  final Color ink;
  final IconData icon;
  final String title;

  /// Score ou « Mes écoles ». `null` tant que l'étape n'est pas faite.
  final String? value;

  /// Texte du bouton blanc, affiché quand [value] est `null`.
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String? v = value;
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
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                right: -20,
                bottom: -22,
                child: ExcludeSemantics(
                  child: Transform.rotate(
                    angle: -0.21,
                    child: Icon(icon, size: 104, color: Colors.white.withOpacity(0.25)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title, style: _u(22, FontWeight.w800, Colors.white, spacing: -0.4)),
                    ),
                    if (v == null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(action, style: _u(12.5, FontWeight.w800, ink)),
                      )
                    else
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(v,
                            style: _u(27, FontWeight.w800, Colors.white, height: 1.1, spacing: -0.8)),
                      ),
                  ],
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
//  « VOIR MA CHANCE » — ouvre directement le simulateur (plus de vidéo)
// ─────────────────────────────────────────────────────────────────────────
class _ChanceCard extends StatelessWidget {
  const _ChanceCard();

  @override
  Widget build(BuildContext context) {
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
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            settings: const RouteSettings(name: 'app:/chance'),
            builder: (_) => const ChanceScreen(),
          )),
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
                      Text('Ton classement école par école', style: _u(12, FontWeight.w600, const Color(0xFFE3FFF2))),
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
                  child: Text('Voir ›', style: _u(13, FontWeight.w800, _kMintDark)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
