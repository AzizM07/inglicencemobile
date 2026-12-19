#!/usr/bin/env node
// GATE_V1 — branche le blocage des anciennes versions (et la maintenance) dans l'app.
// Usage (racine du projet Flutter) :  node scripts/patch-version-gate.js
// Idempotent : on peut le relancer sans risque. CRLF géré.
const fs = require("fs");
const path = require("path");

const ROOT = process.cwd();
if (!fs.existsSync(path.join(ROOT, "pubspec.yaml"))) {
  console.error("Lance ce script depuis la racine du projet (là où est pubspec.yaml).");
  process.exit(1);
}
if (!fs.existsSync(path.join(ROOT, "lib/services/version_gate.dart"))) {
  console.error("lib/services/version_gate.dart manque : dézippe d'abord le zip.");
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


withFile("lib/main.dart", (f) => {
  addImport(f, "import 'services/version_gate.dart';");
  rep(f, "VersionGate.init", "  final bool onboardingVu = await OnboardingScreen.aEteVu();",
    "  await VersionGate.init(); // GATE_V1 (blocage des anciennes versions)\n  final bool onboardingVu = await OnboardingScreen.aEteVu();",
    "VersionGate.init()");
  if (!f.s.includes("VersionGate.wrap")) {
    const old = "builder: (context, child) => StatsTapCapture(child: child ?? const SizedBox.shrink()), // STATS_V1";
    if (f.s.includes(old)) {
      f.s = f.s.replace(old, "builder: (context, child) => VersionGate.wrap(StatsTapCapture(child: child ?? const SizedBox.shrink())), // STATS_V1 GATE_V1");
    } else {
      rep(f, "builder", "      navigatorKey: AdOverlay.navigatorKey,\n",
        "      navigatorKey: AdOverlay.navigatorKey,\n      builder: (context, child) => VersionGate.wrap(child ?? const SizedBox.shrink()), // GATE_V1\n", "VersionGate.wrap");
    }
  }
});

if (failures.length) {
  console.log("\n⚠️  Points à vérifier :");
  for (const m of failures) console.log("  - " + m);
}
console.log(changed.length ? "\nModifié :\n  " + [...new Set(changed)].join("\n  ") : "\nRien à changer (déjà appliqué).");
process.exit(failures.length ? 2 : 0);
