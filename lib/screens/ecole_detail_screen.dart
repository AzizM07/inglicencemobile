import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/dataset_service.dart';
import '../services/score_a_store.dart';
import '../logic/score_e_engine.dart' as engine;
import '../services/ad_service.dart';
import '../widgets/anchored_banner_ad.dart';
import 'score_a_screen.dart';

/// Détails d'une école : port de afficher() + renderEcole() + onCalculer().
///
/// DESIGN — simple, bleu + corail uniquement :
///  • header COMPACT : retour + sigle + nom sur une ligne, Score A en pastille
///    (pas de code école) ;
///  • toutes les spécialités sont OUVERTES ;
///  • chaque carte : bandeau bleu clair (code + nom) + liseré bleu à gauche,
///    séparées par un espace net — aucune icône ;
///  • licences acceptées + formule (opérations) TOUJOURS visibles ;
///  • choix (année / type / licence) PRÉ-REMPLI avec la 1re option, et le
///    champ « clignote » quelques secondes pour montrer qu'on peut le changer ;
///  • notes /20 (limitées 0 → 20) + bouton « Calculer » (navy) ;
///  • seuils et autres formules repliés sous « Seuils et autres formules » ;
///  • BANNIÈRE PUB FIXE en bas (style Sofascore) : reste visible pendant le
///    scroll ; n'occupe aucune place tant qu'elle n'est pas chargée.
/// Logique inchangée : score_e_engine, crosswalk, seuils, interstitiel.

const Color _kPageBg = Color(0xFFF4F5F9);
const Color _kFieldBg = Color(0xFFF4F5F9);
const Color _kMuted = Color(0xFF8A90A8);
const Color _kSoftText = Color(0xFF4A5070);
const Color _kHint = Color(0xFFB4BAD0);
const Color _kLine = Color(0xFFECEEF4);
const Color _kBlueSoft = Color(0xFFE8EDFF);
const Color _kCoral = Color(0xFFFF6B5B);
const Color _kCoralSoft = Color(0xFFFFECE9);
const Color _kCoralText = Color(0xFFD2493A);
const Color _kNavy = Color(0xFF14183A);

/// Nuance des cartes : (fond du bandeau, couleur d'accent) — bleu pour toutes.
const List<(Color, Color)> _kTints = [
  (Color(0xFFEEF1FF), Color(0xFF3D5AFE)),
];

/// Nombre au format français : 54.98 -> « 54,98 ».
String _fr(num v) => v.toStringAsFixed(2).replaceAll('.', ',');

class EcoleDetailScreen extends StatefulWidget {
  const EcoleDetailScreen({super.key, required this.ecoleId});
  final String ecoleId;

  @override
  State<EcoleDetailScreen> createState() => _EcoleDetailScreenState();
}

class _Bundle {
  final Map<String, dynamic> dataEcole;
  final Map<String, dynamic>? formulesEcole;
  final dynamic admis2026, admis2025;
  final double? scoreA;
  _Bundle(this.dataEcole, this.formulesEcole, this.admis2026, this.admis2025, this.scoreA);
}

class _EcoleDetailScreenState extends State<EcoleDetailScreen> {
  late Future<_Bundle> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Bundle> _load() async {
    final results = await Future.wait([
      DatasetService.load('data'),
      DatasetService.load('formules_score_e'),
      DatasetService.load('admis_2026').catchError((_) => null),
      DatasetService.load('admis_2025').catchError((_) => null),
    ]);
    final data = results[0];
    final formules = results[1];

    Map<String, dynamic>? pick(dynamic ds) {
      final list = ((ds?['ecoles']) as List?)?.cast<Map<String, dynamic>>() ?? [];
      final m = list.where((e) => e['id'] == widget.ecoleId);
      return m.isEmpty ? null : m.first;
    }

    final dataEcole = pick(data);
    if (dataEcole == null) {
      throw Exception('Aucune école avec l\'identifiant "${widget.ecoleId}".');
    }
    final scoreA = await ScoreAStore.readScoreA();
    return _Bundle(dataEcole, pick(formules), results[2], results[3], scoreA);
  }

  /// Ouvre le calcul du Score A, puis recharge la fiche au retour.
  Future<void> _openScoreA() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const Scaffold(body: ScoreAScreen())),
    );
    if (!mounted) return;
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // icônes claires sur le header bleu
      child: Scaffold(
        backgroundColor: _kPageBg,
        // Pub fixe en bas (pas de navbar sur cette page) : elle ne bouge pas
        // quand on scrolle. Rien n'est affiché tant qu'elle n'est pas chargée.
        bottomNavigationBar: const AnchoredBannerAd(),
        body: FutureBuilder<_Bundle>(
          future: _future,
          builder: (context, snap) {
            final e = snap.data?.dataEcole;
            final sigle = (e?['sigle'] ?? '').toString().trim();
            final nom = (e?['nom'] ?? '').toString().trim();
            return Column(
              children: [
                _CompactHeader(
                  title: sigle.isNotEmpty ? sigle : (nom.isNotEmpty ? nom : '…'),
                  subtitle: sigle.isNotEmpty ? nom : '',
                  scoreA: snap.data?.scoreA,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Expanded(child: _body(snap)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _body(AsyncSnapshot<_Bundle> snap) {
    if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snap.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('${snap.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.gray)),
        ),
      );
    }
    final b = snap.data!;
    final specs = ((b.formulesEcole?['specialites']) as List?)
            ?.cast<Map<String, dynamic>>() ??
        [];
    final n = specs.length;

    // Pas de SafeArea : le padding bas inclut la barre système Android.
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
          12, 12, 12, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (b.scoreA == null) ...[
          _NoScoreA(onCalculer: _openScoreA),
          const SizedBox(height: 12),
        ],
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            n == 0 ? 'Aucune spécialité' : '$n spécialité${n > 1 ? 's' : ''}',
            style: const TextStyle(fontSize: 12.5, color: _kMuted),
          ),
        ),
        if (b.formulesEcole == null || specs.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text('Aucune formule pour cette école.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.gray)),
          )
        else
          for (int i = 0; i < specs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _SpecCard(
                key: ValueKey('spec_$i'),
                spec: specs[i],
                tint: _kTints[i % _kTints.length],
                dataEcole: b.dataEcole,
                admis2026: b.admis2026,
                admis2025: b.admis2025,
                scoreA: b.scoreA,
              ),
            ),
      ],
    );
  }
}

/// Header bleu compact : ← · sigle (+ nom) · pastille Score A.
class _CompactHeader extends StatelessWidget {
  const _CompactHeader({
    required this.title,
    required this.subtitle,
    required this.scoreA,
    required this.onBack,
  });
  final String title, subtitle;
  final double? scoreA;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, top + 8, 14, 14),
      decoration: const BoxDecoration(
        color: AppColors.blue,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.white.withOpacity(.18),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onBack,
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 21),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFFDCE3FF))),
              ],
            ),
          ),
          if (scoreA != null) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.18),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('Score A ${_fr(scoreA!)}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Invitation corail : pas encore de Score A → ouvre l'écran Score A.
class _NoScoreA extends StatelessWidget {
  const _NoScoreA({required this.onCalculer});
  final VoidCallback onCalculer;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _kCoralSoft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onCalculer,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Expanded(
              child: Text('Calcule d\'abord ton Score A pour avoir ton verdict',
                  style: TextStyle(fontSize: 13, height: 1.35, color: _kCoralText)),
            ),
            Icon(Icons.chevron_right_rounded, color: _kCoralText),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  SPÉCIALITÉ (carte ouverte, nuance bleue ou corail)
// ─────────────────────────────────────────────────────────────────────────

class _SpecCard extends StatefulWidget {
  const _SpecCard({
    super.key,
    required this.spec,
    required this.dataEcole,
    required this.admis2026,
    required this.admis2025,
    required this.scoreA,
    required this.tint,
  });
  final Map<String, dynamic> spec;
  final Map<String, dynamic> dataEcole;
  final dynamic admis2026, admis2025;
  final double? scoreA;
  final (Color, Color) tint; // (fond du bandeau, accent)

  @override
  State<_SpecCard> createState() => _SpecCardState();
}

class _SpecCardState extends State<_SpecCard> {
  late final List<Map<String, dynamic>> _groupes;
  late final List<String> _codes;
  late final List<String> _dataCodes; // codes mappés (crosswalk)
  late final List<String> _licencesCanoniques;
  late final String _ecoleId;

  int? _selectedIdx; // index de groupe choisi
  String? _pickedLicence; // licence choisie (mode « licence exacte »)
  int? _licVerifOpt; // option choisie (mode « licence vérifiée »)
  bool _pulse = false; // fait clignoter le champ de choix pré-rempli
  String? _suggestion;
  final Map<String, TextEditingController> _noteCtrls = {};
  String? _calcError;
  num? _scoreE;
  bool _showDetails = false;

  @override
  void initState() {
    super.initState();
    _ecoleId = widget.dataEcole['id'].toString();
    _groupes = ((widget.spec['groupes_licences']) as List?)
            ?.cast<Map<String, dynamic>>() ??
        [];
    _codes = engine.specCodes(widget.spec);
    final cw = engine.kManualCrosswalk[_ecoleId] ?? {};
    _dataCodes = _codes.map((c) => cw[c] ?? c).toList();

    final canon = <String>[];
    for (final c in _codes) {
      final found = engine.findLicencesForCode(widget.dataEcole, c, _ecoleId);
      if (found != null) {
        for (final l in found) {
          if (!canon.contains(l)) canon.add(l);
        }
      }
    }
    _licencesCanoniques = canon;

    // Une seule formule → sélection directe.
    if (_groupes.length == 1) {
      _selectedIdx = 0;
    } else if (_groupes.length > 1) {
      // Plusieurs formules → on pré-remplit avec le 1er choix pour que la
      // carte ne soit jamais vide, et on fait clignoter le champ.
      if (_splitParAnnee || _splitParCandidature || _splitParLicVerif) {
        _selectedIdx = 0;
        if (_splitParLicVerif) _licVerifOpt = 0;
        _pulse = true;
      } else if (_licencesCanoniques.isNotEmpty) {
        _applyLicence(_licencesCanoniques.first);
        _pulse = true;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _noteCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  // --- modes de sélection (port de renderEcole) ---
  bool get _plusieurs => _groupes.length > 1;

  List<String?> get _annees => _groupes.map((g) => g['annee_cible'] as String?).toList();
  bool get _splitParAnnee {
    final distinct = _annees.where((x) => x != null).toSet();
    return _plusieurs && distinct.length == _groupes.length;
  }

  List<String?> get _types =>
      _groupes.map((g) => g['type_candidature'] as String?).toList();
  bool get _splitParCandidature {
    final distinct = _types.where((x) => x != null).toSet();
    return !_splitParAnnee && _plusieurs && distinct.length == _groupes.length;
  }

  List<dynamic>? get _licencesVerifiees =>
      (widget.spec['licences_verifiees'] is List)
          ? widget.spec['licences_verifiees'] as List
          : null;
  bool get _splitParLicVerif {
    final lv = _licencesVerifiees;
    return _plusieurs && lv != null && lv.length == _groupes.length;
  }

  String _candidatureLabel(String? t) {
    if (t == 'interne') return 'Candidat interne (déjà inscrit ici)';
    if (t == 'externe') return 'Candidat externe (licence obtenue ailleurs)';
    return t ?? '';
  }

  void _onPickLicenceAuto(String licenceAr) {
    setState(() {
      _pulse = false;
      _applyLicence(licenceAr);
    });
  }

  /// Choisit la formule correspondant à la licence (sans setState).
  void _applyLicence(String licenceAr) {
    _pickedLicence = licenceAr;
    _resetCalc();
    final res = engine.meilleurGroupePourLicence(licenceAr, _groupes);
    if (res.ambigu) {
      _suggestion = 'Plusieurs formules se ressemblent : vérifie-les dans « Seuils et autres formules ».';
      _selectedIdx = null;
    } else if (res.groupe != null && res.score > 0) {
      _suggestion = null;
      _selectedIdx = _groupes.indexOf(res.groupe!);
    } else {
      _suggestion = 'Aucune correspondance fiable : vérifie les formules dans « Seuils et autres formules ».';
      _selectedIdx = null;
    }
  }

  void _resetCalc() {
    _calcError = null;
    _scoreE = null;
  }

  void _calculer() {
    FocusScope.of(context).unfocus();
    final g = (_selectedIdx != null) ? _groupes[_selectedIdx!] : null;
    final formule = g?['formule'] as Map<String, dynamic>?;
    if (formule == null) return;
    final vars = ((formule['variables']) as List?)?.cast<Map<String, dynamic>>() ?? [];

    final values = <String, num>{};
    final manquantes = <String>[];
    for (final v in vars) {
      final id = v['id'] as String;
      final raw = _noteCtrls[id]?.text.trim() ?? '';
      if (raw.isEmpty) {
        manquantes.add(v['label'].toString());
      } else {
        values[id] = double.tryParse(raw.replaceAll(',', '.')) ?? 0;
      }
    }
    if (manquantes.isNotEmpty) {
      setState(() {
        _calcError = 'Merci de renseigner : ${manquantes.join(', ')}';
        _scoreE = null;
      });
      return;
    }
    try {
      final paliers = (widget.spec['bareme']?['paliers']) as List?;
      final score = engine.computeScore(formule, values, paliers);
      setState(() {
        _calcError = null;
        _scoreE = (score * 100).round() / 100;
      });
      InterstitialAdService.registerAction(); // calcul Score E réussi
    } catch (e) {
      setState(() {
        _calcError = 'Erreur de calcul : $e';
        _scoreE = null;
      });
    }
  }

  // ── Seuils (référence 2026, sinon 2025) ──
  engine.Seuils? get _s2026 =>
      engine.seuilsForYear(widget.admis2026, _ecoleId, _dataCodes, '2026');
  engine.Seuils? get _s2025 =>
      engine.seuilsForYear(widget.admis2025, _ecoleId, _dataCodes, '2025');

  ({engine.Seuils seuils, String year})? get _ref {
    final a = _s2026, b = _s2025;
    if (a != null && (a.dernier != null || a.premier != null)) {
      return (seuils: a, year: '2026');
    }
    if (b != null && (b.dernier != null || b.premier != null)) {
      return (seuils: b, year: '2025');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final code = _codes.isEmpty ? '' : _codes.join(' / ');
    final nom = (widget.spec['nom'] ?? '').toString();
    final (Color bandBg, Color accent) = widget.tint;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Colors.white,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Bandeau teinté : code + nom ──
                Container(
                  color: bandBg,
                  padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (code.isNotEmpty)
                        Text(code,
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: accent)),
                      Text(nom,
                          style: const TextStyle(
                              fontSize: 16.5,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink)),
                    ],
                  ),
                ),
                // ── Contenu (toujours ouvert) ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
                  child: _content(),
                ),
              ],
            ),
            // ── Liseré à gauche, couleur de la carte ──
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: accent),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    final g = _selectedIdx != null ? _groupes[_selectedIdx!] : null;
    final formule = g?['formule'] as Map<String, dynamic>?;
    final vars = ((formule?['variables']) as List?)?.cast<Map<String, dynamic>>() ?? [];
    final texte = formule?['texte']?.toString();

    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(t, style: const TextStyle(fontSize: 12, color: _kMuted)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Licences acceptées par cette spécialité (toujours visibles)
        if (_licencesCanoniques.isNotEmpty) ...[
          label('Licences acceptées'),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final l in _licencesCanoniques)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: _kFieldBg, borderRadius: BorderRadius.circular(8)),
                    child: Text(l,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontSize: 13, color: _kSoftText)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Choix éventuel (année / type / licence), pré-rempli + clignotant
        ..._selector(),

        // Formule
        if (g != null) ...[
          label('Formule'),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FB),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              (texte != null && texte.isNotEmpty)
                  ? texte
                  : 'Formule non disponible${g['remarque'] != null ? ' — ${g['remarque']}' : ''}.',
              style: const TextStyle(fontSize: 13.5, height: 1.55, color: _kSoftText),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Notes
        if (vars.isNotEmpty) ...[
          label('Tes notes sur 20'),
          for (final v in vars) _noteRow(v),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Material(
              color: _kNavy,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _calculer,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text('Calculer',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ),
            ),
          ),
          if (_calcError != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_calcError!,
                  style: const TextStyle(fontSize: 13, color: _kCoralText)),
            ),
          if (_scoreE != null) ...[
            const SizedBox(height: 12),
            _verdict(_scoreE!),
          ],
        ],

        // Licences et seuils (repliés)
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _showDetails = !_showDetails),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              const Expanded(
                child: Text('Seuils et autres formules',
                    style: TextStyle(fontSize: 13, color: _kMuted)),
              ),
              AnimatedRotation(
                turns: _showDetails ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 20, color: _kHint),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _showDetails ? _details(g) : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  // ── Choix de la formule ──
  List<Widget> _selector() {
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(t, style: const TextStyle(fontSize: 12.5, color: _kMuted)),
        );

    if (_splitParAnnee || _splitParCandidature) {
      return [
        label(_splitParAnnee ? "Année d'accès visée" : 'Type de candidature'),
        _Pulse(
          active: _pulse,
          child: DropdownButtonFormField<int>(
          value: _selectedIdx,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _kMuted),
          style: const TextStyle(fontSize: 14.5, color: AppColors.ink),
          decoration: _fieldDecoration(),
          hint: const Text('Choisir', style: TextStyle(fontSize: 14, color: _kHint)),
          items: [
            for (int gi = 0; gi < _groupes.length; gi++)
              DropdownMenuItem(
                value: gi,
                child: Text(
                  _splitParAnnee ? (_annees[gi] ?? '') : _candidatureLabel(_types[gi]),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() {
            _pulse = false;
            _selectedIdx = v;
            _resetCalc();
          }),
        )),
        _changeHint(),
        const SizedBox(height: 14),
      ];
    }

    if (_splitParLicVerif) {
      final options = <MapEntry<String, int>>[];
      for (int gi = 0; gi < _licencesVerifiees!.length; gi++) {
        final entry = _licencesVerifiees![gi];
        final arr = entry is List ? entry : [entry];
        for (final l in arr) {
          options.add(MapEntry(l.toString(), gi));
        }
      }
      return [
        label('Ta licence exacte'),
        _Pulse(
          active: _pulse,
          // Valeur = index de l'OPTION (une formule peut avoir plusieurs
          // licences : des valeurs uniques évitent l'erreur du Dropdown).
          child: DropdownButtonFormField<int>(
          value: _licVerifOpt,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _kMuted),
          style: const TextStyle(fontSize: 14.5, color: AppColors.ink),
          decoration: _fieldDecoration(),
          hint: const Text('Choisir', style: TextStyle(fontSize: 14, color: _kHint)),
          items: [
            for (int i = 0; i < options.length; i++)
              DropdownMenuItem(
                value: i,
                child: Text(options[i].key,
                    textDirection: TextDirection.rtl, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _pulse = false;
            _licVerifOpt = v;
            _selectedIdx = v == null ? null : options[v].value;
            _resetCalc();
          }),
        )),
        _changeHint(),
        const SizedBox(height: 14),
      ];
    }

    if (_plusieurs && _licencesCanoniques.isNotEmpty) {
      return [
        label('Ta licence exacte'),
        _Pulse(
          active: _pulse,
          child: DropdownButtonFormField<String>(
          value: _pickedLicence,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _kMuted),
          style: const TextStyle(fontSize: 14.5, color: AppColors.ink),
          decoration: _fieldDecoration(),
          hint: const Text('Choisir', style: TextStyle(fontSize: 14, color: _kHint)),
          items: [
            for (final l in _licencesCanoniques)
              DropdownMenuItem(
                value: l,
                child: Text(l,
                    textDirection: TextDirection.rtl, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) _onPickLicenceAuto(v);
          },
        )),
        _changeHint(),
        if (_suggestion != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_suggestion!,
                style: const TextStyle(fontSize: 12, height: 1.4, color: _kMuted)),
          ),
        const SizedBox(height: 14),
      ];
    }

    return const [];
  }

  /// Petite aide sous le champ pré-rempli (visible tant qu'il clignote).
  Widget _changeHint() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topLeft,
      child: _pulse
          ? const Padding(
              padding: EdgeInsets.only(top: 6, left: 2),
              child: Text('Choisi par défaut · touche pour changer',
                  style: TextStyle(fontSize: 11.5, color: AppColors.blue)),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// Ligne de note : matière à gauche, champ (0 → 20) à droite.
  Widget _noteRow(Map<String, dynamic> v) {
    final id = v['id'] as String;
    final ctrl = _noteCtrls.putIfAbsent(id, () => TextEditingController());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(
          child: Text(v['label'].toString(),
              style: const TextStyle(fontSize: 14.5, color: AppColors.ink)),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 96,
          child: TextField(
            controller: ctrl,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 15, color: AppColors.ink),
            inputFormatters: const [_MoyenneFormatter(max: 20)],
            decoration: _fieldDecoration(hint: '—'),
          ),
        ),
      ]),
    );
  }

  /// UN seul bloc résultat : verdict + Score général (+ Score E en petit).
  Widget _verdict(num scoreE) {
    final a = widget.scoreA;

    // Sans Score A : on montre juste le Score E.
    if (a == null) {
      return _resultBox(
        bg: _kFieldBg,
        fg: AppColors.ink,
        icon: Icons.functions_rounded,
        title: 'Score E : ${_fr(scoreE)}',
        subtitle: 'Calcule ton Score A pour obtenir ton verdict.',
      );
    }

    // Score général = 0,7·A + 0,3·E, arrondi à 2 décimales (comme le JS).
    final sg = ((0.7 * a + 0.3 * scoreE) * 100).round() / 100;
    final ref = _ref;
    final dernier = ref?.seuils.dernier;

    if (ref == null || dernier == null) {
      return _resultBox(
        bg: _kFieldBg,
        fg: AppColors.ink,
        icon: Icons.info_outline_rounded,
        title: 'Score général : ${_fr(sg)}',
        subtitle: 'Score E ${_fr(scoreE)} · seuils non disponibles pour cette filière.',
      );
    }

    final d = sg - dernier;
    final sub = 'Score général ${_fr(sg)} · dernier admis ${ref.year} : $dernier';
    if (d >= 2) {
      return _resultBox(
          bg: _kBlueSoft,
          fg: AppColors.blue,
          icon: Icons.check_circle_rounded,
          title: 'Admissible probable',
          subtitle: sub);
    } else if (d >= -2) {
      return _resultBox(
          bg: _kCoralSoft,
          fg: _kCoralText,
          icon: Icons.warning_amber_rounded,
          title: 'Limite',
          subtitle: sub);
    }
    return _resultBox(
        bg: _kCoral,
        fg: Colors.white,
        icon: Icons.cancel_rounded,
        title: 'Difficile',
        subtitle: sub);
  }

  Widget _resultBox({
    required Color bg,
    required Color fg,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: fg)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 12, height: 1.4, color: fg.withOpacity(.85))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Contenu de « Détails » : formule, Score E, licences, seuils, autres formules.
  Widget _details(Map<String, dynamic>? g) {
    final s26 = _s2026, s25 = _s2025;

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(t,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: _kMuted)),
        );
    Widget plain(String t) => Text(t,
        style: const TextStyle(fontSize: 13.5, height: 1.55, color: _kSoftText));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_scoreE != null) ...[
          title('Score E calculé'),
          plain(_fr(_scoreE!)),
        ],
        if (s26 != null || s25 != null) ...[
          title('Seuils d\'admission'),
          for (final item in [('2026', s26), ('2025', s25)])
            if (item.$2 != null)
              plain('${item.$1} · dernier ${item.$2!.dernier ?? '—'} · premier ${item.$2!.premier ?? '—'}'
                  '${item.$2!.nb != null ? ' · ${item.$2!.nb} admis' : ''}'),
          const SizedBox(height: 4),
          const Text('Indicatif : comparaison au dernier admis, marge ±2. Les seuils changent chaque année.',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: _kMuted)),
        ],
        if (_plusieurs) ...[
          title('Toutes les formules'),
          for (final gr in _groupes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: plain('• ${((gr['formule']?['texte']) ?? 'Formule non disponible').toString()}'),
            ),
        ],
      ],
    );
  }

}

// ─────────────────────────────────────────────────────────────────────────
//  CHAMPS
// ─────────────────────────────────────────────────────────────────────────

/// Champ : fond gris clair, sans bordure, contour bleu au focus.
InputDecoration _fieldDecoration({String? hint}) {
  OutlineInputBorder border(Color c, [double w = 0]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _kHint, fontSize: 14),
    isDense: true,
    filled: true,
    fillColor: _kFieldBg,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: border(Colors.transparent),
    focusedBorder: border(AppColors.blue, 1.5),
    border: border(Colors.transparent),
  );
}

/// Limite la saisie d'une note à [0 ; max] avec au plus 2 décimales.
class _MoyenneFormatter extends TextInputFormatter {
  const _MoyenneFormatter({this.max = 20});
  final double max;

  static final RegExp _pattern = RegExp(r'^\d{0,2}([.,]\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;
    if (!_pattern.hasMatch(text)) return oldValue;
    final v = double.tryParse(text.replaceAll(',', '.'));
    if (v != null && v > max) return oldValue;
    return newValue;
  }
}



// ─────────────────────────────────────────────────────────────────────────
//  CLIGNOTEMENT DU CHAMP PRÉ-REMPLI
// ─────────────────────────────────────────────────────────────────────────

/// Fait « respirer » un contour bleu autour de [child] tant que [active]
/// est vrai, pendant au plus [_maxDuration], pour signaler que le choix
/// pré-rempli peut être changé. S'arrête dès que l'utilisateur choisit.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  static const Duration _maxDuration = Duration(seconds: 6);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  Timer? _stopTimer;

  @override
  void initState() {
    super.initState();
    if (widget.active) _start();
  }

  void _start() {
    _c.repeat(reverse: true);
    _stopTimer?.cancel();
    _stopTimer = Timer(_maxDuration, _stop);
  }

  void _stop() {
    _stopTimer?.cancel();
    if (!mounted) return;
    _c.animateTo(0, duration: const Duration(milliseconds: 200));
  }

  @override
  void didUpdateWidget(covariant _Pulse old) {
    super.didUpdateWidget(old);
    if (old.active && !widget.active) _stop();
    if (!old.active && widget.active) _start();
  }

  @override
  void dispose() {
    _stopTimer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.blue.withOpacity(0.15 + 0.7 * t),
              width: 1.5,
            ),
            color: AppColors.blue.withOpacity(0.06 * t),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}