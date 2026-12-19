#!/usr/bin/env node
// STATS_V2 — à lancer APRÈS patch-stats-app.js : rattache chaque pub à son écran
// et note si l'utilisateur y était vraiment quand la pub s'est chargée / affichée.
// Usage (racine du projet Flutter) :  node scripts/patch-stats-app-v2.js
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


function reAll(f, what, re, repl, marker) {
  if (marker && f.s.includes(marker)) return;
  if (!re.test(f.s)) { failures.push(`${f.rel} : repère introuvable → ${what}`); return; }
  re.lastIndex = 0;
  f.s = f.s.replace(re, repl);
}

// vérifie que la v1 est là
{
  const m = load("lib/main.dart");
  if (!m || !m.s.includes("StatsRouteObserver()")) {
    console.error("Lance d'abord : node scripts/patch-stats-app.js");
    process.exit(1);
  }
}

withFile("lib/services/ad_service.dart", (f) => {
  rep(f, "logAdLoaded host", "void logAdLoaded(String where) {", "void logAdLoaded(String where, {String? host}) {", "logAdLoaded(String where, {String? host})");
  rep(f, "loaded host", "StatsService.ad('loaded', _statsAdKind(where)); // STATS_V1", "StatsService.ad('loaded', _statsAdKind(where), host: host); // STATS_V1", "_statsAdKind(where), host: host");
  rep(f, "logAdError host", "void logAdError(String where, Object error) {", "void logAdError(String where, Object error, {String? host}) {", "Object error, {String? host}");
  rep(f, "failed host", "StatsService.ad('failed', _statsAdKind(where), error: error); // STATS_V1", "StatsService.ad('failed', _statsAdKind(where), error: error, host: host); // STATS_V1", "error: error, host: host");
});

function banner(rel, cls, listener, ctorOld, ctorNew, fieldAfter, depInsertBefore) {
  withFile(rel, (f) => {
    rep(f, "ctor", ctorOld, ctorNew, "this.host");
    rep(f, "field host", fieldAfter[0], fieldAfter[1], "final String? host;");
    rep(f, "didChangeDependencies", depInsertBefore,
      "  String? _host; // STATS_V2\n\n  @override\n  void didChangeDependencies() {\n    super.didChangeDependencies();\n    _host = StatsService.hostOf(context, widget.host); // STATS_V2\n    _listener.host = _host;\n  }\n\n" + depInsertBefore,
      "_host = StatsService.hostOf");
    rep(f, "request host", "StatsService.ad('request', 'banner'); // STATS_V1", "StatsService.ad('request', 'banner', host: _host); // STATS_V1", "'banner', host: _host");
    reAll(f, "logAdLoaded", /logAdLoaded\('Bannière'\)/g, "logAdLoaded('Bannière', host: _host)", "logAdLoaded('Bannière', host: _host)");
    reAll(f, "logAdError", /logAdError\('Bannière', ('init LevelPlay'|e)\);/g, "logAdError('Bannière', $1, host: _host);", "logAdError('Bannière', e, host: _host)");
    rep(f, "listener host", listener[0], listener[1], "String? host; // STATS_V2");
    rep(f, "impression host", "StatsService.ad('impression', 'banner'); // STATS_V1", "StatsService.ad('impression', 'banner', host: host); // STATS_V1", "'banner', host: host");
    rep(f, "click host", "StatsService.ad('click', 'banner'); // STATS_V1", "StatsService.ad('click', 'banner', host: host); // STATS_V1", "'click', 'banner', host: host");
  });
}
banner("lib/widgets/sticky_banner_ad.dart", "StickyBannerAd",
  ["  _StickyListener({required this.onLoaded, required this.onFailed});", "  _StickyListener({required this.onLoaded, required this.onFailed});\n  String? host; // STATS_V2"],
  "const StickyBannerAd({super.key, this.active = true});", "const StickyBannerAd({super.key, this.active = true, this.host});",
  ["  final bool active;\n", "  final bool active;\n\n  /// Écran qui contient la bannière (stats). Le nom de la route est utilisé en priorité.\n  final String? host;\n"],
  "  @override\n  void didUpdateWidget(StickyBannerAd old) {");
banner("lib/widgets/anchored_banner_ad.dart", "AnchoredBannerAd",
  ["  _BannerListener({required this.onLoaded, required this.onFailed});", "  _BannerListener({required this.onLoaded, required this.onFailed});\n  String? host; // STATS_V2"],
  "const AnchoredBannerAd({super.key, this.safeArea = true});", "const AnchoredBannerAd({super.key, this.safeArea = true, this.host});",
  ["  final bool safeArea;\n", "  final bool safeArea;\n\n  /// Écran qui contient la bannière (stats). Le nom de la route est utilisé en priorité.\n  final String? host;\n"],
  "  @override\n  void initState() {");

// anchored : la bannière est créée avec onPlatformViewCreated → la requête utilise _host
withFile("lib/widgets/native_ad_preload.dart", (f) => {
  rep(f, "native request", "StatsService.ad('request', 'native'); // STATS_V1", "StatsService.ad('request', 'native', pool: true); // STATS_V1", "'native', pool: true");
  rep(f, "native loaded", "StatsService.ad('loaded', 'native'); // STATS_V1", "StatsService.ad('loaded', 'native', pool: true); // STATS_V1", "'loaded', 'native', pool: true");
  rep(f, "native failed", "StatsService.ad('failed', 'native', error: e.error); // STATS_V1", "StatsService.ad('failed', 'native', error: e.error, pool: true); // STATS_V1", "error: e.error, pool: true");
  rep(f, "native click", "StatsService.ad('click', 'native')", "StatsService.ad('click', 'native', host: StatsService.screen)", "'click', 'native', host");
  rep(f, "native impression", "StatsService.ad('impression', 'native'); // STATS_V1", "StatsService.ad('impression', 'native', host: StatsService.screen); // STATS_V1", "'impression', 'native', host");
});

withFile("lib/screens/home_screen.dart", (f) => {
  rep(f, "rewarded request", "StatsService.ad('request', 'rewarded'); // STATS_V1", "StatsService.ad('request', 'rewarded', host: 'app:/home'); // STATS_V1", "'request', 'rewarded', host");
  rep(f, "rewarded reward", "StatsService.ad('reward', 'rewarded'); // STATS_V1", "StatsService.ad('reward', 'rewarded', host: 'app:/home'); // STATS_V1", "'reward', 'rewarded', host");
  rep(f, "rewarded impression", "StatsService.ad('impression', 'rewarded'); // STATS_V1", "StatsService.ad('impression', 'rewarded', host: 'app:/home'); // STATS_V1", "'impression', 'rewarded', host");
  rep(f, "rewarded click", "StatsService.ad('click', 'rewarded'); // STATS_V1", "StatsService.ad('click', 'rewarded', host: 'app:/home'); // STATS_V1", "'click', 'rewarded', host");
  reAll(f, "logAdLoaded rewarded", /logAdLoaded\('Récompensé'\)/g, "logAdLoaded('Récompensé', host: 'app:/home')", "logAdLoaded('Récompensé', host");
  reAll(f, "logAdError rewarded", /logAdError\('Récompensé', error\)/g, "logAdError('Récompensé', error, host: 'app:/home')", "logAdError('Récompensé', error, host");
});

withFile("lib/screens/score_a_screen.dart", (f) => {
  rep(f, "banner host", "StickyBannerAd(active: widget.active)", "StickyBannerAd(active: widget.active, host: 'app:/score-a')", "host: 'app:/score-a'");
});
withFile("lib/screens/score_e_screen.dart", (f) => {
  rep(f, "banner host", "StickyBannerAd(active: widget.active)", "StickyBannerAd(active: widget.active, host: 'app:/score-e')", "host: 'app:/score-e'");
});

if (failures.length) {
  console.log("\n⚠️  Points à vérifier :");
  for (const m of failures) console.log("  - " + m);
}
console.log(changed.length ? "\nModifié :\n  " + [...new Set(changed)].join("\n  ") : "\nRien à changer (déjà appliqué).");
process.exit(failures.length ? 2 : 0);
