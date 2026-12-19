#!/usr/bin/env node
// STATS_V1 — branche le suivi maison (écrans, boutons, actions, pubs) dans l'app.
// Usage (depuis la racine du projet Flutter) :  node scripts/patch-stats-app.js
// Idempotent : on peut le relancer sans risque. CRLF géré.
const fs = require("fs");
const path = require("path");

const ROOT = process.cwd();
if (!fs.existsSync(path.join(ROOT, "pubspec.yaml"))) {
  console.error("Lance ce script depuis la racine du projet (là où est pubspec.yaml).");
  process.exit(1);
}
if (!fs.existsSync(path.join(ROOT, "lib/services/stats_service.dart"))) {
  console.error("lib/services/stats_service.dart manque : dézippe d'abord le zip.");
  process.exit(1);
}

const failures = [];
const changed = [];

function load(rel) {
  const p = path.join(ROOT, rel);
  if (!fs.existsSync(p)) return null;
  const raw = fs.readFileSync(p, "utf8");
  const crlf = raw.includes("\r\n");
  return { p, rel, crlf, s: raw.replace(/\r\n/g, "\n"), orig: raw };
}
function save(f) {
  const out = f.crlf ? f.s.replace(/\n/g, "\r\n") : f.s;
  if (out !== f.orig) {
    const tmp = f.p + ".tmp";
    fs.writeFileSync(tmp, out);
    fs.renameSync(tmp, f.p);
    changed.push(f.rel);
  }
}
function addImport(f, line) {
  if (f.s.includes(line)) return;
  const lines = f.s.split("\n");
  let last = -1;
  for (let i = 0; i < Math.min(lines.length, 80); i++) {
    if (/^import /.test(lines[i])) {
      let j = i;
      while (!lines[j].trimEnd().endsWith(";") && j < lines.length - 1) j++;
      last = j;
      i = j;
    }
  }
  if (last < 0) throw new Error("pas d'import trouvé");
  lines.splice(last + 1, 0, line);
  f.s = lines.join("\n");
}
// remplace une seule occurrence ; ignore si `marker` est déjà présent
function rep(f, what, find, repl, marker) {
  if (marker && f.s.includes(marker)) return;
  const idx = typeof find === "string" ? f.s.indexOf(find) : f.s.search(find);
  if (idx < 0) {
    failures.push(`${f.rel} : repère introuvable → ${what}`);
    return;
  }
  if (typeof find === "string") f.s = f.s.slice(0, idx) + repl + f.s.slice(idx + find.length);
  else f.s = f.s.replace(find, repl);
}

function withFile(rel, fn) {
  const f = load(rel);
  if (!f) {
    failures.push(`${rel} : fichier absent`);
    return;
  }
  try {
    fn(f);
    save(f);
  } catch (e) {
    failures.push(`${rel} : ${e.message}`);
  }
}

// ── main.dart ────────────────────────────────────────────────────────────
withFile("lib/main.dart", (f) => {
  addImport(f, "import 'services/stats_service.dart';");
  rep(f, "StatsService.init", "  InterstitialAdService.load();\n  final bool onboardingVu",
    "  StatsService.init(); // STATS_V1 (sans await : ne bloque pas le démarrage)\n  InterstitialAdService.load();\n  final bool onboardingVu",
    "StatsService.init()");
  rep(f, "observer + capture des boutons", "      navigatorKey: AdOverlay.navigatorKey,\n",
    "      navigatorKey: AdOverlay.navigatorKey,\n      navigatorObservers: [StatsRouteObserver()], // STATS_V1\n      builder: (context, child) => StatsTapCapture(child: child ?? const SizedBox.shrink()), // STATS_V1\n",
    "StatsRouteObserver()");
  rep(f, "_go", "  void _go(int i) => setState(() => _index = i);",
    "  void _go(int i) {\n    if (i != _index) StatsService.tab(i); // STATS_V1\n    setState(() => _index = i);\n  }",
    "StatsService.tab(i)");
  // écran de test pubs (nom de route)
  rep(f, "LevelPlayTestScreen route", "MaterialPageRoute<void>(\n                    builder: (_) => const LevelPlayTestScreen(),",
    "MaterialPageRoute<void>(\n                    settings: const RouteSettings(name: 'app:/test-pubs'),\n                    builder: (_) => const LevelPlayTestScreen(),",
    "name: 'app:/test-pubs'");
});

// ── ad_service.dart ──────────────────────────────────────────────────────
withFile("lib/services/ad_service.dart", (f) => {
  addImport(f, "import 'stats_service.dart';");
  rep(f, "logAdLoaded", "void logAdLoaded(String where) {\n  debugPrint('[ADS] ✅ $where chargée');\n}",
    "String _statsAdKind(String where) {\n  final w = where.toLowerCase();\n  if (w.contains('banni')) return 'banner';\n  if (w.contains('natif')) return 'native';\n  if (w.contains('interstit')) return 'interstitial';\n  if (w.contains('r\\u00e9comp') || w.contains('recomp')) return 'rewarded';\n  return 'other';\n}\n\nvoid logAdLoaded(String where) {\n  debugPrint('[ADS] ✅ $where chargée');\n  StatsService.ad('loaded', _statsAdKind(where)); // STATS_V1\n}",
    "_statsAdKind");
  rep(f, "logAdError", "void logAdError(String where, Object error) {\n  debugPrint('[ADS] ❌ $where échec : $error');\n}",
    "void logAdError(String where, Object error) {\n  debugPrint('[ADS] ❌ $where échec : $error');\n  StatsService.ad('failed', _statsAdKind(where), error: error); // STATS_V1\n}",
    "StatsService.ad('failed'");
  rep(f, "interstitiel request", "      ..setListener(_InterstitialListener());\n    _ad!.loadAd();",
    "      ..setListener(_InterstitialListener());\n    StatsService.ad('request', 'interstitial'); // STATS_V1\n    _ad!.loadAd();",
    "StatsService.ad('request', 'interstitial')");
  rep(f, "interstitiel impression", "  void onAdDisplayed(LevelPlayAdInfo adInfo) {}",
    "  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'interstitial'); // STATS_V1",
    "StatsService.ad('impression', 'interstitial')");
  rep(f, "interstitiel clic", "  void onAdClicked(LevelPlayAdInfo adInfo) {}",
    "  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'interstitial'); // STATS_V1",
    "StatsService.ad('click', 'interstitial')");
});

// ── bannière collée ──────────────────────────────────────────────────────
withFile("lib/widgets/sticky_banner_ad.dart", (f) => {
  addImport(f, "import '../services/stats_service.dart';");
  rep(f, "banner request", "    s.loadAd();\n", "    StatsService.ad('request', 'banner'); // STATS_V1\n    s.loadAd();\n",
    "StatsService.ad('request', 'banner')");
  rep(f, "banner impression", "  void onAdDisplayed(LevelPlayAdInfo adInfo) {}",
    "  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'banner'); // STATS_V1",
    "StatsService.ad('impression', 'banner')");
  rep(f, "banner clic", "  void onAdClicked(LevelPlayAdInfo adInfo) {}",
    "  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'banner'); // STATS_V1",
    "StatsService.ad('click', 'banner')");
});

// ── bannière ancrée ──────────────────────────────────────────────────────
withFile("lib/widgets/anchored_banner_ad.dart", (f) => {
  addImport(f, "import '../services/stats_service.dart';");
  rep(f, "banner request", "onPlatformViewCreated: () => _key.currentState?.loadAd(),",
    "onPlatformViewCreated: () {\n                  StatsService.ad('request', 'banner'); // STATS_V1\n                  _key.currentState?.loadAd();\n                },",
    "StatsService.ad('request', 'banner')");
  rep(f, "banner impression", "  void onAdDisplayed(LevelPlayAdInfo adInfo) {}",
    "  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'banner'); // STATS_V1",
    "StatsService.ad('impression', 'banner')");
  rep(f, "banner clic", "  void onAdClicked(LevelPlayAdInfo adInfo) {}",
    "  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'banner'); // STATS_V1",
    "StatsService.ad('click', 'banner')");
});

// ── natives préchargées ──────────────────────────────────────────────────
withFile("lib/widgets/native_ad_preload.dart", (f) => {
  addImport(f, "import '../services/stats_service.dart';");
  rep(f, "native request", "    startedAt = DateTime.now();\n    try {\n      ad.loadAd();",
    "    startedAt = DateTime.now();\n    StatsService.ad('request', 'native'); // STATS_V1\n    try {\n      ad.loadAd();",
    "StatsService.ad('request', 'native')");
  rep(f, "native loaded", "    debugPrint('[ADS] ✅ Natif chargé (préchargement)');",
    "    debugPrint('[ADS] ✅ Natif chargé (préchargement)');\n    StatsService.ad('loaded', 'native'); // STATS_V1",
    "StatsService.ad('loaded', 'native')");
  rep(f, "native failed", "    debugPrint('[ADS] ❌ Natif échec : ${e.error}');",
    "    debugPrint('[ADS] ❌ Natif échec : ${e.error}');\n    StatsService.ad('failed', 'native', error: e.error); // STATS_V1",
    "StatsService.ad('failed', 'native'");
  rep(f, "native clic", "  void onAdClicked(LevelPlayNativeAd nativeAd, AdInfo adInfo) {}",
    "  void onAdClicked(LevelPlayNativeAd nativeAd, AdInfo adInfo) => StatsService.ad('click', 'native'); // STATS_V1",
    "StatsService.ad('click', 'native')");
  rep(f, "native impression", "    debugPrint('[ADS] 👁 Natif affiché (impression)');",
    "    debugPrint('[ADS] 👁 Natif affiché (impression)');\n    StatsService.ad('impression', 'native'); // STATS_V1",
    "StatsService.ad('impression', 'native')");
});

// ── accueil : pub récompensée + routes + action ──────────────────────────
withFile("lib/screens/home_screen.dart", (f) => {
  addImport(f, "import '../services/stats_service.dart';");
  rep(f, "rewarded request", "    _ad!.loadAd();",
    "    StatsService.ad('request', 'rewarded'); // STATS_V1\n    _ad!.loadAd();",
    "StatsService.ad('request', 'rewarded')");
  rep(f, "rewarded reward", "        onRewarded: () => _rewarded = true,",
    "        onRewarded: () {\n          _rewarded = true;\n          StatsService.ad('reward', 'rewarded'); // STATS_V1\n          StatsService.act('reward_unlock');\n        },",
    "StatsService.ad('reward', 'rewarded')");
  rep(f, "rewarded impression", "  void onAdDisplayed(LevelPlayAdInfo adInfo) {}",
    "  void onAdDisplayed(LevelPlayAdInfo adInfo) => StatsService.ad('impression', 'rewarded'); // STATS_V1",
    "StatsService.ad('impression', 'rewarded')");
  rep(f, "rewarded clic", "  void onAdClicked(LevelPlayAdInfo adInfo) {}",
    "  void onAdClicked(LevelPlayAdInfo adInfo) => StatsService.ad('click', 'rewarded'); // STATS_V1",
    "StatsService.ad('click', 'rewarded')");
  rep(f, "explorer route", ".push(MaterialPageRoute(builder: (_) => screen))",
    ".push(MaterialPageRoute(settings: RouteSettings(name: StatsService.nameOf(screen)), builder: (_) => screen))",
    "StatsService.nameOf(screen)");
  rep(f, "chance route", "Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChanceScreen()));",
    "Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: 'app:/chance'), builder: (_) => const ChanceScreen()));",
    "name: 'app:/chance'");
});

// ── noms des routes poussées ─────────────────────────────────────────────
function routeNames(rel, subs) {
  withFile(rel, (f) => {
    for (const [find, repl, marker] of subs) rep(f, `route ${marker}`, find, repl, marker);
  });
}
routeNames("lib/screens/ecoles_screen.dart", [[
  "MaterialPageRoute(builder: (_) => EcoleInfoScreen(ecole: ecole))",
  "MaterialPageRoute(settings: const RouteSettings(name: 'app:/ecole-info'), builder: (_) => EcoleInfoScreen(ecole: ecole))",
  "name: 'app:/ecole-info'"]]);
routeNames("lib/screens/admis_screen.dart", [[
  "MaterialPageRoute(builder: (_) => _AdmisSchoolScreen(school: school, year: year))",
  "MaterialPageRoute(settings: const RouteSettings(name: 'app:/admis-ecole'), builder: (_) => _AdmisSchoolScreen(school: school, year: year))",
  "name: 'app:/admis-ecole'"]]);
routeNames("lib/screens/chance_screen.dart", [
  ["MaterialPageRoute(builder: (_) => EcoleDetailScreen(ecoleId: ecoleId))",
   "MaterialPageRoute(settings: RouteSettings(name: 'app:/ecole/$ecoleId'), builder: (_) => EcoleDetailScreen(ecoleId: ecoleId))",
   "name: 'app:/ecole/$ecoleId'"],
  ["MaterialPageRoute(builder: (_) => const ScoreAScreen())",
   "MaterialPageRoute(settings: const RouteSettings(name: 'app:/score-a-calcul'), builder: (_) => const ScoreAScreen())",
   "name: 'app:/score-a-calcul'"]]);
routeNames("lib/screens/ecole_info_screen.dart", [[
  "MaterialPageRoute(builder: (_) => EcoleDetailScreen(ecoleId: _id))",
  "MaterialPageRoute(settings: RouteSettings(name: 'app:/ecole/$_id'), builder: (_) => EcoleDetailScreen(ecoleId: _id))",
  "name: 'app:/ecole/$_id'"]]);
routeNames("lib/screens/score_e_screen.dart", [[
  "MaterialPageRoute(builder: (_) => EcoleDetailScreen(ecoleId: id))",
  "MaterialPageRoute(settings: RouteSettings(name: 'app:/ecole/$id'), builder: (_) => EcoleDetailScreen(ecoleId: id))",
  "name: 'app:/ecole/$id'"]]);
routeNames("lib/screens/ecole_detail_screen.dart", [[
  "MaterialPageRoute(builder: (_) => const Scaffold(body: ScoreAScreen()))",
  "MaterialPageRoute(settings: const RouteSettings(name: 'app:/score-a-calcul'), builder: (_) => const Scaffold(body: ScoreAScreen()))",
  "name: 'app:/score-a-calcul'"]]);

// ── actions clés ─────────────────────────────────────────────────────────
withFile("lib/screens/score_a_screen.dart", (f) => {
  rep(f, "calc_scorea", "    InterstitialAdService.registerAction();\n",
    "    StatsService.act('calc_scorea'); // STATS_V1\n    InterstitialAdService.registerAction();\n",
    "StatsService.act('calc_scorea')");
  addImport(f, "import '../services/stats_service.dart';");
});
withFile("lib/screens/ecole_detail_screen.dart", (f) => {
  rep(f, "calc_scoree", "      InterstitialAdService.registerAction(); // calcul Score E réussi",
    "      StatsService.act('calc_scoree', label: _ecoleId); // STATS_V1\n      InterstitialAdService.registerAction(); // calcul Score E réussi",
    "StatsService.act('calc_scoree'");
  addImport(f, "import '../services/stats_service.dart';");
});

if (failures.length) {
  console.log("\n⚠️  Points à vérifier :");
  for (const m of failures) console.log("  - " + m);
}
console.log(changed.length ? "\nModifié :\n  " + changed.join("\n  ") : "\nRien à changer (déjà appliqué).");
process.exit(failures.length ? 2 : 0);
