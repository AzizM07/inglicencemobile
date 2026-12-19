// onboarding_screen.dart — écran de bienvenue (3 pages). ONBOARDING_V2
//
// Design validé : carte illustrée colorée par page, petite carte d'aperçu de
// l'app, titre + texte, points + « 1 / 3 », boutons Retour / Suivant.
//
// Au premier lancement il est affiché PAR-DESSUS l'accueil
// (voir services/first_launch.dart) : la pub de l'accueil charge pendant que
// l'utilisateur lit ces pages.

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/stats_service.dart';

const Color _kBlue = Color(0xFF3B5BFF);
const Color _kInk = Color(0xFF1E2340);
const Color _kMuted = Color(0xFF5A6080);
const Color _kChip = Color(0xFFF1F2F8);
const Color _kDotOff = Color(0xFFD9DCEA);

TextStyle _u(double size, FontWeight w, Color c, {double? height, double? ls}) =>
    GoogleFonts.urbanist(
        fontSize: size, fontWeight: w, color: c, height: height, letterSpacing: ls);

class _Slide {
  final String image;
  final Color bg; // fond de la carte illustrée
  final Color accent; // sur-titre + point actif
  final String kicker;
  final String title;
  final String text;
  const _Slide(this.image, this.bg, this.accent, this.kicker, this.title, this.text);
}

const List<_Slide> _slides = [
  _Slide(
    'assets/images/welcome1.png',
    Color(0xFFE3E8FF),
    Color(0xFF3B5BFF),
    'SCORE E · ÉCOLES D\'INGÉNIEURS',
    'Ton orientation,\ncalculée en 2 min',
    'Entre tes moyennes de licence : l\'app calcule ton Score E selon la formule de chaque école.',
  ),
  _Slide(
    'assets/images/welcome2.png',
    Color(0xFFFFF0EC),
    Color(0xFFC2492F),
    'ADMIS 2025 · TA CHANCE',
    'Où peux-tu\nvraiment aller ?',
    'Compare ton score aux derniers admis et vois ta chance, école par école.',
  ),
  _Slide(
    'assets/images/welcome3.png',
    Color(0xFFE3F7EE),
    Color(0xFF1F8A5B),
    'TOUT AU MÊME ENDROIT',
    'Prêt à préparer\nton concours ?',
    'Fiches des écoles, formules de calcul et listes d\'admis, mises à jour chaque année.',
  ),
];

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onTermine;

  const OnboardingScreen({super.key, required this.onTermine});

  static const String _cle = 'onboarding_vu';

  /// true si l'utilisateur a déjà vu l'écran de bienvenue.
  static Future<bool> aEteVu() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_cle) ?? false;
  }

  static Future<void> _marquerVu() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cle, true);
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;
  bool _fini = false;

  bool get _derniere => _page == _slides.length - 1;

  @override
  void initState() {
    super.initState();
    StatsService.page('app:/onboarding/1');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _terminer({required bool passe}) async {
    if (_fini) return;
    _fini = true;
    StatsService.act(passe ? 'onboarding_skip' : 'onboarding_done',
        label: 'page ${_page + 1}');
    await OnboardingScreen._marquerVu();
    widget.onTermine();
  }

  void _suivant() {
    if (_derniere) {
      _terminer(passe: false);
    } else {
      _controller.nextPage(
          duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    }
  }

  void _precedent() {
    _controller.previousPage(
        duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final _Slide s = _slides[_page];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_page > 0) {
          _precedent();
        } else if (Platform.isAndroid) {
          SystemNavigator.pop();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Column(
                children: [
                  _TopBar(
                    showSkip: !_derniere,
                    onSkip: () => _terminer(passe: true),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _slides.length,
                      onPageChanged: (i) {
                        setState(() => _page = i);
                        StatsService.page('app:/onboarding/${i + 1}');
                      },
                      itemBuilder: (context, i) => _SlideView(index: i),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      for (int i = 0; i < _slides.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOut,
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _page ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _page ? s.accent : _kDotOff,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      const Spacer(),
                      Text('${_page + 1} / ${_slides.length}',
                          style: _u(14, FontWeight.w700, _kMuted)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                        child: _page == 0
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: _SquareButton(
                                  onTap: _precedent,
                                  semantic: 'Retour',
                                  child: const Icon(Icons.chevron_left_rounded,
                                      color: _kInk, size: 28),
                                ),
                              ),
                      ),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _suivant,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kBlue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(_derniere ? 'Commencer' : 'Suivant',
                                    style: _u(17, FontWeight.w800, Colors.white)),
                                const SizedBox(width: 10),
                                const Icon(Icons.arrow_forward_rounded, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Barre du haut : logo + Passer ─────────────────────────────────────────
class _TopBar extends StatelessWidget {
  const _TopBar({required this.showSkip, required this.onSkip});
  final bool showSkip;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: _kBlue, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: Image.asset('assets/images/logo2.png',
                width: 26,
                height: 26,
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
          const SizedBox(width: 10),
          Text('ing-licence', style: _u(18, FontWeight.w800, _kInk)),
          const Spacer(),
          AnimatedOpacity(
            opacity: showSkip ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !showSkip,
              child: Material(
                color: _kChip,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onSkip,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    child: Text('Passer',
                        style: _u(15, FontWeight.w700, const Color(0xFF3F4566))),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton(
      {required this.onTap, required this.semantic, required this.child});
  final VoidCallback onTap;
  final String semantic;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantic,
      child: Material(
        color: _kChip,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(width: 56, height: 56, child: Center(child: child)),
        ),
      ),
    );
  }
}

// ── Une page : carte illustrée + textes ───────────────────────────────────
class _SlideView extends StatelessWidget {
  const _SlideView({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final _Slide s = _slides[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: ColoredBox(
              color: s.bg,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(s.image,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  ),
                  _preview(index),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 26),
        Text(s.kicker, style: _u(12, FontWeight.w800, s.accent, ls: 1)),
        const SizedBox(height: 10),
        Text(s.title, style: _u(30, FontWeight.w800, _kInk, height: 1.12)),
        const SizedBox(height: 10),
        Text(s.text, style: _u(16, FontWeight.w500, _kMuted, height: 1.5)),
      ],
    );
  }

  // Petite carte d'aperçu posée sur l'illustration.
  Widget _preview(int i) {
    const shadow = [
      BoxShadow(color: Color(0x1F1E2340), blurRadius: 24, offset: Offset(0, 10))
    ];
    if (i == 0) {
      return Positioned(
        left: 16,
        bottom: 18,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: shadow),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: _kBlue, borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.bar_chart_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('MON SCORE E',
                      style: _u(11, FontWeight.w700, _kMuted, ls: .4)),
                  Text('Prêt en 2 min', style: _u(18, FontWeight.w800, _kInk)),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (i == 1) {
      Widget row(String name, String level, Color c, Color track, double v) =>
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(name, style: _u(12, FontWeight.w700, _kInk)),
                const Spacer(),
                Text(level, style: _u(12, FontWeight.w700, c)),
              ]),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                    value: v, minHeight: 6, color: c, backgroundColor: track),
              ),
            ],
          );
      return Positioned(
        right: 14,
        bottom: 16,
        width: 150,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: shadow),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row('École A', 'Élevée', const Color(0xFF2A9E72),
                  const Color(0xFFE7F6EE), .82),
              const SizedBox(height: 8),
              row('École B', 'Moyenne', const Color(0xFFD99A1E),
                  const Color(0xFFFBF1DC), .52),
            ],
          ),
        ),
      );
    }
    Widget pill(String t) => Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: shadow),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_rounded, color: Color(0xFF1F8A5B), size: 17),
            const SizedBox(width: 8),
            Text(t, style: _u(13, FontWeight.w700, _kInk)),
          ]),
        );
    return Positioned(
      left: 16,
      bottom: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pill('Fiches écoles'),
          pill('Formules de calcul'),
          pill('Admis 2025'),
        ],
      ),
    );
  }
}
