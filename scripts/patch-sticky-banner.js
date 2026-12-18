#!/usr/bin/env node
// patch-sticky-banner.js — bannière collée sous l'en-tête de Score A + bleu de l'accueil.
// Node uniquement. Sûr : CRLF/LF gérés, atomique (rien n'est écrit si une étape
// échoue), idempotent (relançable sans risque).
//   node scripts/patch-sticky-banner.js          (depuis la racine du projet)
const fs = require('fs');
const path = require('path');

const root = process.cwd();
const P = (p) => path.join(root, p);
const log = [];
const warn = [];
const out = new Map(); // chemin -> contenu final

function read(rel) {
  const f = P(rel);
  if (!fs.existsSync(f)) throw new Error('fichier introuvable : ' + rel + ' (lance le script depuis la racine du projet)');
  const raw = fs.readFileSync(f, 'utf8');
  const crlf = raw.includes('\r\n');
  return { rel, crlf, text: raw.replace(/\r\n/g, '\n') };
}
function stage(file) {
  out.set(file.rel, file.crlf ? file.text.replace(/\n/g, '\r\n') : file.text);
}

// 0) le nouveau widget doit être là
if (!fs.existsSync(P('lib/widgets/sticky_banner_ad.dart')) ||
    !fs.readFileSync(P('lib/widgets/sticky_banner_ad.dart'), 'utf8').includes('STICKY_BANNER_V1')) {
  throw new Error('lib/widgets/sticky_banner_ad.dart manquant ou pas la bonne version : dézippe d\'abord le zip.');
}

// 1) Score A -------------------------------------------------------------
{
  const f = read('lib/screens/score_a_screen.dart');
  let t = f.text;
  let n = 0;

  if (!t.includes("widgets/sticky_banner_ad.dart")) {
    const before = t;
    t = t.replace(/(import '\.\.\/widgets\/app_header\.dart';\n)/, "$1import '../widgets/sticky_banner_ad.dart';\n");
    if (t === before) throw new Error("Score A : import introuvable (app_header.dart)");
    n++;
  }

  if (!/const ScoreAScreen\(\{super\.key, this\.active/.test(t)) {
    const before = t;
    t = t.replace(/const ScoreAScreen\(\{super\.key\}\);/, 'const ScoreAScreen({super.key, this.active = true});\n\n  /// false tant que l\'onglet n\'a jamais été ouvert (la bannière ne démarre pas avant).\n  final bool active;');
    if (t === before) throw new Error('Score A : constructeur ScoreAScreen introuvable');
    n++;
  }

  if (!t.includes('_kHome')) {
    // couleurs de l'accueil
    let before = t;
    t = t.replace(/(const Color _kHint = Color\(0x[0-9A-Fa-f]+\);\n)/, "$1const Color _kHome = Color(0xFF6F86FF); // bleu de l'accueil\nconst Color _kHomeText = Color(0xFF5A72F2); // même bleu, un peu plus foncé pour le texte\n");
    if (t === before) throw new Error('Score A : ligne _kHint introuvable');
    before = t;
    t = t.replace(/(VOTRE SCORE A'[\s\S]{0,450}?color:\s*)AppColors\.blue/, '$1_kHomeText');
    t = t.replace(/AppColors\.blue\b(?!Soft)/g, '_kHome');
    t = t.replace(/Color\(0xFFEEF2FD\),\s*Color\(0xFFE7EBFD\)/, 'Color(0xFFF0F3FF), Color(0xFFE6EBFF)');
    t = t.replace(/Color\(0xFFDBE2FB\)/g, 'Color(0xFFD9E0FF)');
    before = t;
    t = t.replace(/(title:\s*'Calculer le Score A',)/, "$1\n            color: _kHome,");
    if (t === before) throw new Error("Score A : titre 'Calculer le Score A' introuvable");
    n++;
  }

  if (!t.includes('StickyBannerAd(active')) {
    const before = t;
    t = t.replace(/\n([ \t]*)(\/\/ Pas de SafeArea[^\n]*\n(?:[ \t]*\/\/[^\n]*\n)*[ \t]*Expanded\(\s*\n\s*child:\s*ListView\()/, '\n$1StickyBannerAd(active: widget.active),\n$1$2');
    if (t === before) t = t.replace(/\n([ \t]*)(Expanded\(\s*\n\s*child:\s*ListView\()/, '\n$1StickyBannerAd(active: widget.active),\n$1$2');
    if (t === before) throw new Error('Score A : Expanded(ListView) introuvable');
    n++;
  }

  if (/LpNativeAdView\(height: 290/.test(t)) {
    t = t.replace(/\n[ \t]*\/\/ --- Natif juste[^\n]*\n(?:[ \t]*\/\/[^\n]*\n)*[ \t]*const LpNativeAdView\(height: 290, topSpacing: 18\),/, '');
    t = t.replace(/\n[ \t]*const LpNativeAdView\(height: 290, topSpacing: 18\),/, '');
    if (/LpNativeAdView\(/.test(t)) throw new Error('Score A : natif sous le résultat pas retiré proprement');
    n++;
  }
  if (!/LpNativeAdView/.test(t.replace(/import[^\n]*\n/g, ''))) {
    t = t.replace(/import '\.\.\/widgets\/lp_native_ad\.dart';\n/, '');
  }

  f.text = t;
  stage(f);
  log.push('Score A : ' + (n ? n + ' modification(s)' : 'déjà à jour'));
}

// 2) main.dart -----------------------------------------------------------
{
  const f = read('lib/main.dart');
  let t = f.text;
  let n = 0;
  if (!/ScoreAScreen\(active:/.test(t)) {
    const before = t;
    t = t.replace(/const ScoreAScreen\(\),/, 'ScoreAScreen(active: _index == 1),');
    if (t === before) throw new Error('main.dart : const ScoreAScreen() introuvable');
    n++;
  }
  if (!/Visibility\([^)]*AnchoredBannerAd/.test(t.replace(/\n/g, ' '))) {
    const before = t;
    t = t.replace(/const AnchoredBannerAd\(safeArea: false\),/, 'Visibility(\n              visible: _index != 1, // Score A a sa propre bannière collée en haut\n              maintainState: true,\n              child: const AnchoredBannerAd(safeArea: false),\n            ),');
    if (t === before) throw new Error('main.dart : AnchoredBannerAd(safeArea: false) introuvable');
    n++;
  }
  f.text = t;
  stage(f);
  log.push('main.dart : ' + (n ? n + ' modification(s)' : 'déjà à jour'));
}

// 3) bannière du bas : charger quand la vue existe (doc LevelPlay) --------
{
  const rel = 'lib/widgets/anchored_banner_ad.dart';
  if (fs.existsSync(P(rel))) {
    const f = read(rel);
    let t = f.text;
    let n = 0;
    if (!/onPlatformViewCreated/.test(t)) {
      const before = t;
      t = t.replace(/\n[ \t]*\/\/ Le widget doit exister avant de charger[^\n]*\n[ \t]*WidgetsBinding\.instance\.addPostFrameCallback\(\(_\) \{\s*\n[ \t]*_key\.currentState\?\.loadAd\(\);\s*\n[ \t]*\}\);/, '');
      t = t.replace(/(placementName:\s*'DefaultBanner',)/, "$1\n                onPlatformViewCreated: () => _key.currentState?.loadAd(),");
      if (t === before) warn.push('anchored_banner_ad.dart : forme inattendue, pas modifié (la bannière du bas n\'est pas concernée par le test)');
      else n++;
    }
    f.text = t;
    stage(f);
    log.push('anchored_banner_ad.dart : ' + (n ? 'chargement dans onPlatformViewCreated' : 'déjà à jour / inchangé'));
  }
}

// 4) tout est prêt -> on écrit (atomique)
for (const [rel, content] of out) fs.writeFileSync(P(rel), content);
console.log(log.join('\n'));
for (const w of warn) console.log('⚠ ' + w);

try {
  const m = fs.readFileSync(P('lib/main.dart'), 'utf8');
  if (/kAdsTestMode\s*=\s*true/.test(m)) console.log('⚠ kAdsTestMode = true dans lib/main.dart : à passer à false avant la mise en ligne Play Store.');
} catch (_) {}
console.log('OK. Étape suivante : flutter run');
