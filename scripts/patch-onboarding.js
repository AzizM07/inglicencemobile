// patch-onboarding.js — FIRST_LAUNCH_V1
// Nouvel écran de bienvenue + pub de l'accueil chargée pendant la bienvenue.
//   node scripts/patch-onboarding.js
// Modifie lib/main.dart et lib/widgets/lp_native_ad.dart.
// Relançable sans risque (ne fait rien si c'est déjà fait). Rien n'est écrit si une étape échoue.
const fs = require("fs");

const files = {};
function load(p) {
  const raw = fs.readFileSync(p, "utf8");
  files[p] = { crlf: raw.includes("\r\n"), text: raw.replace(/\r\n/g, "\n"), orig: raw };
  return files[p];
}
function fail(msg) {
  console.error("ERREUR : " + msg + "\nAucun fichier modifié.");
  process.exit(1);
}
function rep(f, from, to, what) {
  if (!f.text.includes(from)) fail("introuvable (" + what + ")");
  f.text = f.text.replace(from, to);
}

// ── main.dart ──
const m = load("lib/main.dart");
if (!m.text.includes("FIRST_LAUNCH_V1")) {
  // import
  rep(m, "import 'screens/onboarding_screen.dart';",
    "import 'screens/onboarding_screen.dart';\nimport 'services/first_launch.dart'; // FIRST_LAUNCH_V1", "import onboarding");
  // home : l'accueil est construit sous la bienvenue
  const re = /home: _afficherOnboarding\s*\?\s*OnboardingScreen\(\s*onTermine: \(\) => setState\(\(\) => _afficherOnboarding = false\),\s*\)\s*:\s*const RootShell\(\),/;
  if (!re.test(m.text)) fail("introuvable (home: _afficherOnboarding ... RootShell)");
  m.text = m.text.replace(re,
    "// FIRST_LAUNCH_V1 : au 1er lancement l'accueil est construit SOUS la bienvenue\n" +
    "      // (sa pub charge pendant ce temps et s'ouvre quand l'accueil devient visible).\n" +
    "      home: FirstLaunchHost(\n" +
    "        showOnboarding: _afficherOnboarding,\n" +
    "        child: const RootShell(),\n" +
    "      ),");
  // bouton retour : ignoré par l'accueil tant que la bienvenue le couvre
  rep(m, "  void _onBack() {\n",
    "  void _onBack() {\n    if (FirstLaunch.onboarding.value) return; // FIRST_LAUNCH_V1\n", "_onBack");
}

// ── lp_native_ad.dart ──
const a = load("lib/widgets/lp_native_ad.dart");
if (!a.text.includes("FIRST_LAUNCH_V1")) {
  rep(a, "import 'native_ad_preload.dart';",
    "import 'native_ad_preload.dart';\nimport '../services/first_launch.dart'; // FIRST_LAUNCH_V1", "import native preload");
  const n1 = a.text.split("    super.initState();\n").length - 1;
  if (n1 !== 1) fail("super.initState() trouvé " + n1 + " fois dans lp_native_ad.dart");
  rep(a, "    super.initState();\n",
    "    super.initState();\n    FirstLaunch.onboarding.addListener(_onHold); // FIRST_LAUNCH_V1\n", "initState");
  rep(a, "    _timeout?.cancel();\n    _entry?.destroy();\n",
    "    FirstLaunch.onboarding.removeListener(_onHold); // FIRST_LAUNCH_V1\n    _timeout?.cancel();\n    _entry?.destroy();\n", "dispose");
  rep(a, "  void _onViewCreated() {",
    "  // FIRST_LAUNCH_V1 : la pub reste fermée tant que la bienvenue couvre l'accueil.\n" +
    "  void _onHold() {\n    if (mounted) setState(() {});\n  }\n\n  void _onViewCreated() {", "_onViewCreated");
  rep(a, "tween: Tween<double>(end: _loaded ? 1 : 0),",
    "tween: Tween<double>(end: _loaded && !FirstLaunch.onboarding.value ? 1 : 0),", "tween");
}

// ── vérif des fichiers ajoutés ──
for (const p of ["lib/services/first_launch.dart", "lib/screens/onboarding_screen.dart", "lib/services/stats_service.dart"]) {
  if (!fs.existsSync(p)) fail(p + " manquant (dézippe le zip à la racine du projet)");
}

let changed = 0;
for (const [p, f] of Object.entries(files)) {
  const out = f.crlf ? f.text.replace(/\n/g, "\r\n") : f.text;
  if (out !== f.orig) { fs.writeFileSync(p, out); changed++; console.log("modifié : " + p); }
}
console.log(changed ? "OK (" + changed + " fichiers)" : "Déjà fait, rien à changer.");
