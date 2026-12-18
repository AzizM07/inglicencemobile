// patch-home-ads.js — Ing-Licence : nouvel accueil Z1 + pubs plus rapides.
//
// À lancer depuis la racine du projet :  node scripts/patch-home-ads.js
// Idempotent (relançable sans risque), compatible CRLF / LF.
//
// 1. Vérifie que le zip a bien remplacé home_screen.dart et lp_native_ad.dart.
// 2. Désactive le préchargement natif (inutile : LevelPlay ne charge pas sans vue).
// 3. Corrige le setState de score_e_screen.dart (erreur « returned a Future »).

const fs = require('fs');
const path = require('path');

const root = process.cwd();
let errors = 0;

function edit(rel, fn) {
  const file = path.join(root, rel);
  if (!fs.existsSync(file)) {
    console.log(`✗ introuvable : ${rel}`);
    errors++;
    return;
  }
  const raw = fs.readFileSync(file, 'utf8');
  const crlf = raw.includes('\r\n');
  const src = raw.replace(/\r\n/g, '\n');
  const out = fn(src, rel);
  if (out === null) return;
  if (out === src) return;
  fs.writeFileSync(file + '.tmp', crlf ? out.replace(/\n/g, '\r\n') : out, 'utf8');
  fs.renameSync(file + '.tmp', file);
}

function mustContain(rel, marker) {
  edit(rel, (s) => {
    if (s.includes(marker)) console.log(`✓ ${rel} : nouvelle version en place`);
    else {
      console.log(`✗ ${rel} : ancienne version ! Le zip n'a pas été extrait à la racine du projet.`);
      errors++;
    }
    return null;
  });
}

mustContain('lib/screens/home_screen.dart', 'HOME_Z1_V1');
mustContain('lib/widgets/lp_native_ad.dart', 'NATIVE_COLLAPSE_V1');

edit('lib/widgets/native_ad_preload.dart', (s, rel) => {
  if (/const\s+bool\s+kNativePreload\s*=\s*false\s*;/.test(s)) {
    console.log(`✓ ${rel} : préchargement déjà désactivé`);
    return s;
  }
  const re = /const\s+bool\s+kNativePreload\s*=\s*true\s*;/;
  if (!re.test(s)) {
    console.log(`✗ ${rel} : kNativePreload introuvable`);
    errors++;
    return s;
  }
  console.log(`✓ ${rel} : préchargement désactivé (kNativePreload = false)`);
  return s.replace(re, 'const bool kNativePreload = false;');
});

edit('lib/screens/score_e_screen.dart', (s, rel) => {
  const re = /setState\(\s*\(\)\s*=>\s*_future\s*=\s*Future\.value\(\s*data\s*\)\s*\)\s*;/;
  if (re.test(s)) {
    console.log(`✓ ${rel} : setState corrigé`);
    return s.replace(re, 'setState(() { _future = Future.value(data); });');
  }
  console.log(`✓ ${rel} : setState déjà correct`);
  return s;
});

edit('lib/main.dart', (s) => {
  if (/const\s+bool\s+kAdsTestMode\s*=\s*true\s*;/.test(s)) {
    console.log('! lib/main.dart : kAdsTestMode = true (OK pour tester, à mettre à false avant le Play Store)');
  }
  return null;
});

console.log(errors ? `\n${errors} problème(s) : ne pas commiter.` : '\nTout est bon.');
process.exit(errors ? 1 : 0);
