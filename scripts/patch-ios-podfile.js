// patch-ios-podfile.js — IOS_PODFILE_V1
// Corrige l'échec « pod install » de Codemagic :
//   [!] The 'Pods-Runner' target has transitive dependencies that include statically linked binaries (IronSource)
// Cause : le SDK LevelPlay (IronSource) est un binaire statique, incompatible avec « use_frameworks! » seul.
// Solution officielle du plugin unity_levelplay_mediation : « use_frameworks! :linkage => :static ».
//
//   node scripts/patch-ios-podfile.js
// Crée ios/Podfile s'il n'existe pas, sinon le corrige. Relançable sans risque.
const fs = require("fs");
const path = "ios/Podfile";

const TEMPLATE = `# Podfile de ing_licence — IOS_PODFILE_V1
# iOS 15 minimum (Firebase 12 / LevelPlay).
platform :ios, '15.0'

# CocoaPods analytics sends network stats synchronously affecting flutter build latency.
ENV['COCOAPODS_DISABLE_STATS'] = 'true'

project 'Runner', {
  'Debug' => :debug,
  'Profile' => :release,
  'Release' => :release,
}

def flutter_root
  generated_xcode_build_settings_path = File.expand_path(File.join('..', 'Flutter', 'Generated.xcconfig'), __FILE__)
  unless File.exist?(generated_xcode_build_settings_path)
    raise "#{generated_xcode_build_settings_path} must exist. If you're running pod install manually, make sure \\"flutter pub get\\" is executed first"
  end

  File.foreach(generated_xcode_build_settings_path) do |line|
    matches = line.match(/FLUTTER_ROOT\\=(.*)/)
    return matches[1].strip if matches
  end
  raise "FLUTTER_ROOT not found in #{generated_xcode_build_settings_path}. Try deleting Generated.xcconfig, then run \\"flutter pub get\\""
end

require File.expand_path(File.join('packages', 'flutter_tools', 'bin', 'podhelper'), flutter_root)

flutter_ios_podfile_setup

target 'Runner' do
  # Le SDK LevelPlay (IronSource) est un binaire statique : liaison statique obligatoire.
  use_frameworks! :linkage => :static
  use_modular_headers!

  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  target 'RunnerTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
  end
end
`;

function fail(msg) { console.error("ERREUR : " + msg + "\nAucun fichier modifié."); process.exit(1); }

if (!fs.existsSync("ios")) fail("dossier ios/ introuvable (lance la commande à la racine du projet ing_licence)");

if (!fs.existsSync(path)) {
  fs.writeFileSync(path, TEMPLATE);
  console.log("créé : " + path + " (use_frameworks! :linkage => :static, iOS 15.0)");
  process.exit(0);
}

const raw = fs.readFileSync(path, "utf8");
const crlf = raw.includes("\r\n");
let t = raw.replace(/\r\n/g, "\n");
const before = t;

// 1) liaison statique
if (/^\s*use_frameworks!\s*:linkage\s*=>\s*:static/m.test(t)) {
  // déjà fait
} else if (/^(\s*)use_frameworks!.*$/m.test(t)) {
  t = t.replace(/^(\s*)use_frameworks!.*$/m, "$1use_frameworks! :linkage => :static");
} else if (/^target 'Runner' do\s*$/m.test(t)) {
  t = t.replace(/^target 'Runner' do\s*$/m, "target 'Runner' do\n  use_frameworks! :linkage => :static");
} else {
  fail("ni « use_frameworks! » ni « target 'Runner' do » trouvés dans ios/Podfile");
}

// 2) plateforme iOS 15.0
if (/^\s*#?\s*platform :ios,.*$/m.test(t)) {
  t = t.replace(/^\s*#?\s*platform :ios,.*$/m, "platform :ios, '15.0'");
} else {
  t = "platform :ios, '15.0'\n" + t;
}

if (t === before) { console.log("Déjà fait, rien à changer."); process.exit(0); }
fs.writeFileSync(path, crlf ? t.replace(/\n/g, "\r\n") : t);
console.log("modifié : " + path);
