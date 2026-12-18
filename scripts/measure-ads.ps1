# measure-ads.ps1 — lance Ing-Licence plusieurs fois et mesure la vitesse des pubs.
# Usage (telephone deverrouille, branche en USB) :  .\scripts\measure-ads.ps1
param([int]$Runs = 3, [int]$Wait = 50)

[Console]::OutputEncoding = [Text.Encoding]::UTF8
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
$pkg = 'tn.inglicence.app'
if (-not (Test-Path $adb)) { Write-Host "adb introuvable : $adb"; exit 1 }

function Get-T($line) {
  [datetime]::ParseExact($line.Substring(6, 12), 'HH:mm:ss.fff', [Globalization.CultureInfo]::InvariantCulture)
}

& $adb shell svc power stayon true | Out-Null
$wifi = (& $adb shell settings get global wifi_on | Out-String).Trim()
$report = @("Reseau : " + $(if ($wifi -eq '1') { 'Wi-Fi active' } else { 'Wi-Fi coupe (donnees mobiles)' }) + " | $Runs lancements de $Wait s")
$raw = @()

for ($i = 1; $i -le $Runs; $i++) {
  Write-Host "Lancement $i/$Runs ..."
  & $adb shell am force-stop $pkg | Out-Null
  & $adb logcat -c | Out-Null
  & $adb shell input keyevent KEYCODE_WAKEUP | Out-Null
  & $adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1 | Out-Null

  # L'app tourne ; on fait defiler l'accueil pour declencher les cases de pub.
  Start-Sleep -Seconds 12
  & $adb shell input swipe 540 1700 540 700 400 | Out-Null
  Start-Sleep -Seconds 10
  & $adb shell input swipe 540 1700 540 700 400 | Out-Null
  Start-Sleep -Seconds 10
  & $adb shell input swipe 540 700 540 1700 400 | Out-Null
  Start-Sleep -Seconds ([Math]::Max(1, $Wait - 32))

  $procId = (& $adb shell pidof $pkg | Out-String).Trim()
  if (-not $procId) { $report += "Run ${i} : l'app s'est fermee (crash ?)"; continue }
  $lines = @(& $adb logcat -d --pid=$procId | Select-String '\[ADS-T\]|\[LP\]|\[ADS\]' | ForEach-Object { $_.Line })
  $raw += "--- run $i ---"; $raw += $lines

  $a = $lines | Where-Object { $_ -match 'Init LevelPlay' } | Select-Object -First 1
  $b = $lines | Where-Object { $_ -match 'Init r.{1,3}ussie' } | Select-Object -First 1
  $init = if ($a -and $b) { [int]((Get-T $b) - (Get-T $a)).TotalMilliseconds } else { -1 }

  $loaded = @($lines | Where-Object { $_ -match 'natif charg' } | ForEach-Object { if ($_ -match 'charg.{1,3} : (\d+) ms apr.s loadAd') { [int]$Matches[1] } })
  $shown = @($lines | Where-Object { $_ -match 'natif affich' } | ForEach-Object { if ($_ -match 'affich.{1,3} : (\d+) ms apr.s loadAd') { [int]$Matches[1] } })
  $fails = @($lines | Where-Object { $_ -match 'natif .chec' }).Count
  $drop = @($lines | Where-Object { $_ -match 'abandon' }).Count
  $blk = @($lines | Where-Object { $_ -match 'pub charg.{1,3} : (\d+) ms' } | ForEach-Object { if ($_ -match 'bloc ouvert .{1,6} pub charg.{1,3} : (\d+) ms') { [int]$Matches[1] } })

  $initTxt = if ($init -ge 0) { "$init ms" } else { 'pas finie' }
  $report += "Run $i | init LevelPlay : $initTxt | natifs charges : $($loaded.Count) [apres loadAd : $($loaded -join ', ') ms] | affiches : $($shown.Count) [$($shown -join ', ') ms] | echecs : $fails | ABANDONS apres 10 s : $drop | bloc ouvert -> pub : [$($blk -join ', ') ms]"
}

& $adb shell svc power stayon false | Out-Null
$all = $report + @('', '=== lignes brutes ===') + $raw
$all | Set-Content "$env:USERPROFILE\Downloads\ads-timing.txt" -Encoding UTF8
$all | Set-Clipboard
$all
Write-Host ''
Write-Host 'Resultat copie dans le presse-papiers (et dans Downloads\ads-timing.txt). Colle-le moi.'
