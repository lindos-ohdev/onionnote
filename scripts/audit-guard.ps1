<#
.SYNOPSIS
  OnionNote pre-commit & architecture quality guard (Windows PowerShell 5.1 compatible).
#>
param(
  [switch]$StagedOnly
)

$ErrorActionPreference = 'Stop'
$script:FailCount = 0
$script:WarnCount = 0

function Report-Pass([string]$Message) {
  Write-Output "[PASS] $Message"
}

function Report-Warn([string]$Message) {
  $script:WarnCount++
  Write-Output "[WARN] $Message"
}

function Report-Fail([string]$Message) {
  $script:FailCount++
  Write-Output "[FAIL] $Message"
}

# 1. Tracked generated BuildProfile.ets must remain clean before commit
$dirtyBuildProfiles = @(git status --porcelain -- '*/BuildProfile.ets' 2>$null)
if ($dirtyBuildProfiles.Count -gt 0) {
  Report-Fail ("Generated BuildProfile.ets files have uncommitted changes: " + ($dirtyBuildProfiles -join '; ') + ". Revert via 'git checkout -- */BuildProfile.ets'.")
} else {
  Report-Pass "No dirty BuildProfile.ets files."
}

# 2. Git noreply author check
$authorEmail = (git config user.email 2>$null)
if ([string]::IsNullOrWhiteSpace($authorEmail) -or $authorEmail -notmatch 'users\.noreply\.github\.com') {
  Report-Warn "git user.email ('$authorEmail') is not a GitHub noreply address."
} else {
  Report-Pass "Git commit author uses noreply email ($authorEmail)."
}

# 3. Validate products/default string.json UTF-8 JSON integrity
$stringJsonPath = 'products\default\src\main\resources\base\element\string.json'
if (Test-Path $stringJsonPath) {
  try {
    $stringJsonRaw = [System.IO.File]::ReadAllText($stringJsonPath, [System.Text.Encoding]::UTF8)
    $parsedStrings = $stringJsonRaw | ConvertFrom-Json
    Report-Pass "string.json is valid UTF-8 JSON ($($parsedStrings.string.Count) entries)."
  } catch {
    Report-Fail "string.json failed UTF-8 JSON parse: $($_.Exception.Message)"
  }
}

# 4. Sensitive data & local path scan on added lines in staged/working diff
$diffArgs = if ($StagedOnly) { @('-c', 'core.safecrlf=false', 'diff', '--cached', '--unified=0') } else { @('-c', 'core.safecrlf=false', 'diff', 'HEAD', '--unified=0') }
$prevErrPref = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$rawDiffLines = @(git @diffArgs 2>$null | ForEach-Object { $_.ToString() })
$ErrorActionPreference = $prevErrPref
$sensitivePatterns = @(
  'client_secret',
  'agcgw',
  'developer_id',
  'cp_id',
  'agconnect-services\.json',
  'C:\\Users\\',
  'd:\\d\\',
  '192\.168\.\d+\.\d+',
  '@(gmail|qq|163)\.com'
)
$sensitiveHits = @()
$currentFile = ''
foreach ($line in $rawDiffLines) {
  if ($line -match '^\+\+\+ b/(.+)$') {
    $currentFile = $Matches[1]
    continue
  }
  if ($line -notmatch '^\+(?!\+\+)') { continue }
  if ($currentFile -eq 'scripts/audit-guard.ps1' -or $currentFile -eq 'AGENTS.md' -or $currentFile -match '\.agents/skills/') { continue }
  foreach ($pat in $sensitivePatterns) {
    if ($line -match $pat) {
      $sensitiveHits += "${currentFile}: matched '$pat'"
    }
  }
}
if ($sensitiveHits.Count -gt 0) {
  Report-Fail ("Sensitive/local-path pattern matched in diff: " + (($sensitiveHits | Select-Object -Unique) -join '; '))
} else {
  Report-Pass "Diff scan clean (0 sensitive credentials, personal emails, or local paths in added code)."
}

# 5. ArkUI modal sheet & header structural checks
$designDir = 'products\default\src\main\ets\view\design'
if (Test-Path $designDir) {
  $sheetFiles = Get-ChildItem -Path $designDir -Filter '*.ets' | Where-Object { $_.Name -match 'Sheet\.ets$|^DialogHost\.ets$' }
  $sheetIssues = @()
  $shadowClipIssues = @()
  foreach ($sf in $sheetFiles) {
    $text = [System.IO.File]::ReadAllText($sf.FullName, [System.Text.Encoding]::UTF8)
    if ($text -match "maxHeight:\s*'\d+%'" -and $text -match 'Scroll\(') {
      $hasAreaBudget = $text -match 'onAreaChange'
      $hasLayoutWeight = $text -match '\.layoutWeight\(1\)'
      if (-not $hasAreaBudget -and -not $hasLayoutWeight) {
        $sheetIssues += $sf.Name
      }
    }
    $lines = $text -split "`r?`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -match '\.shadow\(') {
        $lo = [Math]::Max(0, $i - 5)
        $hi = [Math]::Min($lines.Count - 1, $i + 5)
        for ($j = $lo; $j -le $hi; $j++) {
          if ($lines[$j] -match '\.clip\(true\)') {
            $shadowClipIssues += "$($sf.Name):$($j + 1)"
          }
        }
      }
    }
  }
  if ($sheetIssues.Count -gt 0) {
    Report-Warn ("Percentage-capped sheets with Scroll missing onAreaChange/layoutWeight(1): " + ($sheetIssues -join ', '))
  } else {
    Report-Pass "All percentage-capped modal sheets declare viewport-aware Scroll bounds or layoutWeight(1)."
  }
  if ($shadowClipIssues.Count -gt 0) {
    Report-Warn ("Possible .clip(true) on .shadow() card container: " + ($shadowClipIssues -join ', '))
  }
}

# 6. Orphaned string.json & media resource hygiene (advisory)
if (Test-Path $stringJsonPath) {
  $defaultSrcFiles = Get-ChildItem -Path 'products\default\src\main' -Recurse -Include '*.ets','*.json5','*.json' | Where-Object { $_.FullName -ne (Resolve-Path $stringJsonPath).Path }
  $defaultCorpus = ($defaultSrcFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8) }) -join "`n"
  $orphanStrings = @()
  foreach ($entry in $parsedStrings.string) {
    $pEts = 'app\.string\.' + [regex]::Escape($entry.name) + '\b'
    $pRes = '\$string:' + [regex]::Escape($entry.name) + '\b'
    if ($defaultCorpus -notmatch $pEts -and $defaultCorpus -notmatch $pRes) {
      $orphanStrings += $entry.name
    }
  }
  if ($orphanStrings.Count -gt 0) {
    Report-Warn ("Orphaned string.json keys ($($orphanStrings.Count)): " + ($orphanStrings -join ', '))
  } else {
    Report-Pass "Zero orphaned string.json keys."
  }
}

$featureMainDirs = @(Get-ChildItem -Path 'features' -Directory | ForEach-Object { Join-Path $_.FullName 'src\main' } | Where-Object { Test-Path $_ })
$searchRoots = @('products\default\src\main', 'common\src\main', 'AppScope') + $featureMainDirs | Where-Object { Test-Path $_ }
$allEtsJson5 = Get-ChildItem -Path $searchRoots -Recurse -Include '*.ets','*.json5'
$mediaCorpus = ($allEtsJson5 | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8) }) -join "`n"
$unusedMedia = @()
foreach ($mediaDir in @('products\default\src\main\resources\base\media', 'common\src\main\resources\base\media')) {
  if (-not (Test-Path $mediaDir)) { continue }
  foreach ($mf in (Get-ChildItem -Path $mediaDir -File)) {
    $base = [System.IO.Path]::GetFileNameWithoutExtension($mf.Name)
    if ($mediaCorpus -notmatch ("\b" + [regex]::Escape($base) + "\b")) {
      $unusedMedia += ($mf.FullName.Replace((Get-Location).Path + '\', ''))
    }
  }
}
if ($unusedMedia.Count -gt 0) {
  Report-Warn ("Unused media assets ($($unusedMedia.Count)): " + ($unusedMedia -join ', '))
} else {
  Report-Pass "Zero unused media assets."
}

# 7. Header Blank().layoutWeight(1) + God-file & UI-thread sync I/O growth check (advisory)
$headerBlankHits = @()
$srcEts = Get-ChildItem -Path $searchRoots -Recurse -Filter '*.ets'
$bigFiles = @()
$uiSyncIoCount = 0
foreach ($f in $srcEts) {
  $lineCount = [System.IO.File]::ReadAllLines($f.FullName).Length
  if ($lineCount -ge 1500) {
    $bigFiles += "$($f.Name)($lineCount)"
  }
  $raw = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
  if ($f.FullName -match '\\(pages|view)\\') {
    $uiSyncIoCount += ([regex]::Matches($raw, 'fileIo\.\w+Sync\(')).Count
    if ($raw -match 'Blank\(\)[\s\S]{0,80}\.layoutWeight\(1\)' -and $raw -match '\.flexShrink\(1\)') {
      $headerBlankHits += $f.Name
    }
  }
}
if ($headerBlankHits.Count -gt 0) {
  Report-Warn ("Files combining Blank().layoutWeight(1) with flexShrink(1) (verify header overflow): " + ($headerBlankHits -join ', '))
}
if ($bigFiles.Count -gt 0) {
  Report-Warn ("Large ArkTS files >= 1500 lines: " + ($bigFiles -join ', '))
}
if ($uiSyncIoCount -gt 0) {
  Report-Warn ("UI-layer direct fileIo.*Sync calls in pages/view: $uiSyncIoCount")
}

# 8. God-file ratchet (hard gate, 2026-12-10 retro; full per-file coverage 2026-12-12 retro):
#    DesignIndex must never grow past baseline. 2026-12-12 lesson: capping one file merely
#    displaced growth to other files (SettingsSheet +494 lines in 5 days), so ALL >=1500-line
#    files plus fast-growing SettingsSheet are now frozen at their 2026-12-12 counts.
#    Baselines count physical lines via ReadAllLines. Lower only via deliberate extraction
#    refactors (always allowed); raise requires a recorded decision in doc/DEVELOPMENT.md.
$godFileBaselines = @{
  'products\default\src\main\ets\pages\DesignIndex.ets' = 4756
  'products\default\src\main\ets\viewmodel\VaultViewModel.ets' = 3380
  'products\default\src\main\ets\view\design\WysiwygEditorEngine.ets' = 3748
  'products\default\src\main\ets\view\design\WorkspaceView.ets' = 1864
  'products\default\src\main\ets\view\design\EditorPane.ets' = 1815
  'products\default\src\main\ets\view\design\SettingsSheet.ets' = 880
  'features\sync\src\main\ets\engine\SyncEngine.ets' = 1531
  'features\sync\src\main\ets\provider\WebDavProvider.ets' = 1155
}
foreach ($gf in $godFileBaselines.Keys) {
  if (Test-Path $gf) {
    $gfLines = ([System.IO.File]::ReadAllLines((Resolve-Path $gf).Path)).Length
    if ($gfLines -gt $godFileBaselines[$gf]) {
      Report-Fail ("God-file ratchet exceeded: $gf is $gfLines lines (baseline $($godFileBaselines[$gf])). Extract a child component file instead of growing this file; raising the baseline requires a recorded decision in doc/DEVELOPMENT.md.")
    } else {
      Report-Pass ("God-file ratchet OK: $gf at $gfLines/$($godFileBaselines[$gf]) lines.")
    }
  }
}

# 9. System-component-first (2026-12-10 retro): warn when a NEW handwritten modal sheet is added.
#    Also 10: terminology guard - deprecated user-facing term (bookmark wording) must not re-enter string.json.
$newSheets = @()
$terminologyHits = @()
$shuqian = -join @([char]0x4E66, [char]0x7B7E)
$pendingNewFile = $false
$diffFile = ''
foreach ($line in $rawDiffLines) {
  if ($line -match '^new file mode') { $pendingNewFile = $true; continue }
  if ($line -match '^\+\+\+ b/(.+)$') {
    if ($pendingNewFile -and $Matches[1] -match 'view/design/\w+Sheet\.ets$') {
      $newSheets += $Matches[1]
    }
    $pendingNewFile = $false
    $diffFile = $Matches[1]
    continue
  }
  if ($line -match '^\+(?!\+\+)') {
    if ($diffFile -match 'string\.json$' -and $line -match $shuqian) {
      $terminologyHits += ($diffFile + ": deprecated user-facing term '" + $shuqian + "' re-added (unified wording per commit 8fb6904)")
    }
  }
}
if ($newSheets.Count -gt 0) {
  Report-Warn ("New handwritten modal sheet(s) added (system-component-first rule): " + ($newSheets -join '; ') + ". Prefer .bindSheet()/.bindContextMenu()/promptAction/HDS components; a handwritten overlay requires a recorded reason in doc/DEVELOPMENT.md.")
} else {
  Report-Pass "No new handwritten modal sheets (system-component-first rule)."
}
if ($terminologyHits.Count -gt 0) {
  Report-Warn ("Deprecated user-facing terminology in string.json additions: " + ($terminologyHits -join '; '))
} else {
  Report-Pass "User-facing terminology additions clean."
}

# 11. DEVELOPMENT.md session-notes staleness (2026-12-10 retro): newest dated retro section
#     must cover the latest source commit date (products/features/common).
$devDocPath = 'doc\DEVELOPMENT.md'
if (Test-Path $devDocPath) {
  $devDocRaw = [System.IO.File]::ReadAllText((Resolve-Path $devDocPath).Path, [System.Text.Encoding]::UTF8)
  $sectionPrefix = -join @([char]0x8FD1, [char]0x671F, [char]0x53D8, [char]0x66F4)
  $docDates = @([regex]::Matches($devDocRaw, [regex]::Escape($sectionPrefix) + '[' + [char]0xFF08 + '(](\d{4}-\d{2}-\d{2})') | ForEach-Object { $_.Groups[1].Value })
  $srcLastDate = [string](git log -1 --format=%ad --date=short -- products features common 2>$null)
  $srcLastDate = $srcLastDate.Trim()
  if ($docDates.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($srcLastDate)) {
    $maxDocDate = ($docDates | Sort-Object -Descending | Select-Object -First 1)
    if ($srcLastDate -gt $maxDocDate) {
      Report-Warn ("DEVELOPMENT.md session notes stale: latest source commit $srcLastDate but newest dated section is $maxDocDate. Append a dated session section for the current work before committing.")
    } else {
      Report-Pass "DEVELOPMENT.md session notes cover latest source commit date ($srcLastDate)."
    }
  }
}

# 12. Late-night source commit daylight re-verification (2026-12-14 retro, rule 17):
#     a source commit authored 00:00-06:59 must be daylight-re-verified (core-path smoke on
#     three emulators) and noted in doc/DEVELOPMENT.md with a same-or-later dated section
#     before pushing or cutting a release. Advisory WARN, not FAIL.
#     2026-12-24 fix: previously only `git log -1` (the newest commit) was inspected, so a
#     late-night commit was silently masked by any later same-or-next-day commit
#     (c1e6527 00:08 slipped through this way). Now scan EVERY recent source commit.
$maxDocDateLate = ''
if (Test-Path $devDocPath) {
  $devDocRaw2 = [System.IO.File]::ReadAllText((Resolve-Path $devDocPath).Path, [System.Text.Encoding]::UTF8)
  $sectionPrefix2 = -join @([char]0x8FD1, [char]0x671F, [char]0x53D8, [char]0x66F4)
  $docDates2 = @([regex]::Matches($devDocRaw2, [regex]::Escape($sectionPrefix2) + '[' + [char]0xFF08 + '(](\d{4}-\d{2}-\d{2})') | ForEach-Object { $_.Groups[1].Value })
  if ($docDates2.Count -gt 0) {
    $maxDocDateLate = ($docDates2 | Sort-Object -Descending | Select-Object -First 1)
  }
}
$lateCommits = @()
foreach ($line in @(git log --since='30 days ago' --format='%ad|%h|%s' --date=format:'%Y-%m-%d %H' -- products features common 2>$null)) {
  if ([string]::IsNullOrWhiteSpace($line)) { continue }
  $parts = $line.Split('|')
  if ($parts.Count -lt 3) { continue }
  $stamp = $parts[0].Trim()
  if ($stamp -notmatch '^(\d{4}-\d{2}-\d{2}) (\d{2})$') { continue }
  $commitDate = $Matches[1]
  $commitHour = [int]$Matches[2]
  if ($commitHour -ge 0 -and $commitHour -lt 7) {
    if ([string]::IsNullOrWhiteSpace($maxDocDateLate) -or $commitDate -gt $maxDocDateLate) {
      $lateCommits += "$commitDate $($parts[1]) $($parts[2])"
    }
  }
}
if ($lateCommits.Count -gt 0) {
  Report-Warn ("Late-night source commits (00:00-06:59) without a same-or-later DEVELOPMENT.md section (newest: '$maxDocDateLate'): " + (($lateCommits | Select-Object -First 5) -join '; ') + ". Re-verify core paths in daylight (three-emulator smoke) and append a dated DEVELOPMENT.md section recording the result before push/release (rule 17).")
} else {
  Report-Pass "All source commits in the last 30 days authored 00:00-06:59 are covered by a DEVELOPMENT.md section."
}

# 13. Locale string-key parity (2026-12-21 retro, rule 18 chain C): every locale's string.json
#     must expose the identical set of "name" keys as its module's base locale. A key added to
#     only one locale (hand-translation drift, e.g. the zh_Hant 自動自動 typo fixed in 2c11d96)
#     silently falls back at runtime with no compile error. Hard FAIL gate.
$localeGroups = @(
  @{
    Base = 'products\default\src\main\resources\base\element\string.json'
    Locales = @(
      'products\default\src\main\resources\en\element\string.json',
      'products\default\src\main\resources\zh_Hant\element\string.json'
    )
  },
  @{
    Base = 'features\markdown\src\main\resources\base\element\string.json'
    Locales = @(
      'features\markdown\src\main\resources\en\element\string.json',
      'features\markdown\src\main\resources\zh_Hant\element\string.json'
    )
  }
)
foreach ($grp in $localeGroups) {
  if (-not (Test-Path $grp.Base)) { continue }
  try {
    $baseRaw = [System.IO.File]::ReadAllText((Resolve-Path $grp.Base).Path, [System.Text.Encoding]::UTF8)
    $baseKeys = @([regex]::Matches($baseRaw, '"name"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    foreach ($loc in $grp.Locales) {
      if (-not (Test-Path $loc)) {
        Report-Fail "Locale file missing: $loc (base has $($baseKeys.Count) keys). Create it with the identical key set."
        continue
      }
      $locRaw = [System.IO.File]::ReadAllText((Resolve-Path $loc).Path, [System.Text.Encoding]::UTF8)
      $locKeys = @([regex]::Matches($locRaw, '"name"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
      $missingInLoc = @($baseKeys | Where-Object { $locKeys -notcontains $_ })
      $extraInLoc = @($locKeys | Where-Object { $baseKeys -notcontains $_ })
      if ($missingInLoc.Count -gt 0 -or $extraInLoc.Count -gt 0) {
        $detail = @()
        if ($missingInLoc.Count -gt 0) { $detail += "missing $($missingInLoc.Count) [" + (($missingInLoc | Select-Object -First 5) -join ', ') + "]" }
        if ($extraInLoc.Count -gt 0) { $detail += "extra $($extraInLoc.Count) [" + (($extraInLoc | Select-Object -First 5) -join ', ') + "]" }
        Report-Fail ("Locale parity broken in $loc vs base ($($baseKeys.Count) keys): " + ($detail -join '; ') + ". Keep all locales' key sets identical.")
      } else {
        Report-Pass "Locale parity OK: $loc matches base key set ($($baseKeys.Count) keys)."
      }
    }
  } catch {
    Report-Warn "Locale parity check skipped for $($grp.Base): $($_.Exception.Message)"
  }
}

# 15. Repeat templateId registration contract (2026-12-21 retro, rule 6 chain D): a .templateId()
#     callback returning a non-empty template name must have a matching .template('<name>', ...)
#     registered on the same Repeat; an unregistered name is a runtime crash (95ee136). This is a
#     runtime string contract invisible to the compiler, so verify statically. Advisory WARN.
$etsWithRepeat = Get-ChildItem -Path $searchRoots -Recurse -Filter '*.ets' | Where-Object { $_.FullName -notmatch '\\\.(test|preview)\\|testability' }
$templateIdIssues = @()
foreach ($ef in $etsWithRepeat) {
  $raw = [System.IO.File]::ReadAllText($ef.FullName, [System.Text.Encoding]::UTF8)
  if ($raw -notmatch '\.templateId\(') { continue }
  $registered = @{}
  foreach ($m in [regex]::Matches($raw, '\.template\(\s*''([^'']+)''')) {
    $registered[$m.Groups[1].Value] = $true
  }
  foreach ($m in [regex]::Matches($raw, '\.templateId\([\s\S]*?(?=\)\s*\.\w+|\)\s*\n)')) {
    foreach ($sm in [regex]::Matches($m.Value, '''([^'']+)''')) {
      $name = $sm.Groups[1].Value
      if ($name.Length -gt 0 -and -not $registered.ContainsKey($name)) {
        $templateIdIssues += "$($ef.Name): templateId returns '$name' with no .template('$name', ...) registration"
      }
    }
  }
}
if ($templateIdIssues.Count -gt 0) {
  Report-Warn ("Repeat templateId without matching .template() registration: " + ($templateIdIssues -join '; '))
} else {
  Report-Pass "All Repeat templateId return values have matching .template() registrations."
}

# 16. DesignPalette fallback color parity (2026-12-24 review): DesignPalette hardcodes
#     '#RRGGBB' fallbacks for Canvas/RichEditor (which cannot take $r resources). Those hex
#     values duplicate resources/{base,dark}/element/color.json with no compiler check, so a
#     palette tweak that only touches color.json silently drifts the canvas rendering.
#     Hard FAIL: every default*() fallback must equal the matching color.json value.
$palettePath = 'products\default\src\main\ets\viewmodel\DesignPalette.ets'
$colorFiles = @(
  @{ Mode = 'light'; Path = 'products\default\src\main\resources\base\element\color.json' },
  @{ Mode = 'dark'; Path = 'products\default\src\main\resources\dark\element\color.json' }
)
if ((Test-Path $palettePath) -and (Test-Path $colorFiles[0].Path)) {
  try {
    $paletteRaw = [System.IO.File]::ReadAllText((Resolve-Path $palettePath).Path, [System.Text.Encoding]::UTF8)
    $colorValues = @{}
    foreach ($cf in $colorFiles) {
      if (-not (Test-Path $cf.Path)) { continue }
      $raw = [System.IO.File]::ReadAllText((Resolve-Path $cf.Path).Path, [System.Text.Encoding]::UTF8)
      foreach ($m in [regex]::Matches($raw, '"name"\s*:\s*"([^"]+)"\s*,\s*"value"\s*:\s*"(#[0-9A-Fa-f]{6,8})"')) {
        $colorValues["$($cf.Mode)|$($m.Groups[1].Value)"] = $m.Groups[2].Value
      }
    }
    $paletteDrift = @()
    $checkedPalette = 0
    foreach ($fn in @(
      @{ Fn = 'defaultTextPrimary'; Res = 'design_text_primary' },
      @{ Fn = 'defaultTextSecondary'; Res = 'design_text_secondary' },
      @{ Fn = 'defaultSurfaceSolid'; Res = 'design_surface_solid' },
      @{ Fn = 'defaultAccent'; Res = 'design_accent' },
      @{ Fn = 'defaultOnAccent'; Res = 'design_on_accent' }
    )) {
      $bodyMatch = [regex]::Match($paletteRaw, "static\s+$($fn.Fn)\s*\(([\s\S]*?)\n\s*\}")
      if (-not $bodyMatch.Success) { continue }
      $body = $bodyMatch.Value
      $darkHex = [regex]::Match($body, "\?\s*'(#[0-9A-Fa-f]{6})'")
      $lightHex = [regex]::Match($body, ":\s*'(#[0-9A-Fa-f]{6})'")
      if ($darkHex.Success) {
        $checkedPalette++
        $expected = $colorValues["dark|$($fn.Res)"]
        if ($expected -and $darkHex.Groups[1].Value.ToUpper() -ne $expected.ToUpper()) {
          $paletteDrift += "$($fn.Fn) dark $($darkHex.Groups[1].Value) != color.json $expected"
        }
      }
      if ($lightHex.Success) {
        $checkedPalette++
        $expected = $colorValues["light|$($fn.Res)"]
        if ($expected -and $lightHex.Groups[1].Value.ToUpper() -ne $expected.ToUpper()) {
          $paletteDrift += "$($fn.Fn) light $($lightHex.Groups[1].Value) != color.json $expected"
        }
      }
    }
    if ($paletteDrift.Count -gt 0) {
      Report-Fail ("DesignPalette fallback colors drifted from color.json: " + ($paletteDrift -join '; ') + ". Update the hardcoded fallbacks together with the resource palette.")
    } else {
      Report-Pass "DesignPalette fallback colors match color.json ($checkedPalette values checked)."
    }
  } catch {
    Report-Warn "DesignPalette parity check skipped: $($_.Exception.Message)"
  }
} else {
  Report-Pass "DesignPalette parity check skipped (file not present)."
}

# 17. Permission & AGC Profile reminder (2026-12-24): warn whenever any module.json5 adds or
#     changes ohos.permission.* entries so Debug + Release AGC profiles (.p7b) are updated and
#     re-verified via hap-sign-tool verify-profile before building or releasing.
$permDiffLines = @()
foreach ($cmdOut in @(
  (git diff HEAD -- '**/module.json5' 2>$null),
  (git diff --cached -- '**/module.json5' 2>$null)
)) {
  foreach ($l in @($cmdOut)) {
    if ($l -match '^[+-]\s*"name"\s*:\s*"(ohos\.permission\.[^"]+)"') {
      $permDiffLines += $l.Trim()
    }
  }
}
$permDiffUnique = @($permDiffLines | Select-Object -Unique)
$entryModuleJson = 'products\default\src\main\module.json5'
$declaredPerms = @()
if (Test-Path $entryModuleJson) {
  $mjRaw = [System.IO.File]::ReadAllText((Resolve-Path $entryModuleJson).Path, [System.Text.Encoding]::UTF8)
  $declaredPerms = @([regex]::Matches($mjRaw, '"name"\s*:\s*"(ohos\.permission\.[^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
}
if ($permDiffUnique.Count -gt 0) {
  Report-Warn ("module.json5 permissions changed (" + ($permDiffUnique -join '; ') + "). REMINDER: Apply/update the permission in AGC, download BOTH new Debug and Release .p7b profiles, update local build-profile.json5 (keep skip-worktree), and re-verify allowed-acls via hap-sign-tool verify-profile before building/releasing.")
} else {
  Report-Pass ("No uncommitted permission changes in module.json5 (declared: " + ($declaredPerms -join ', ') + ").")
}

Write-Output "--- SUMMARY: FAIL=$($script:FailCount), WARN=$($script:WarnCount) ---"
if ($script:FailCount -gt 0) {
  exit 1
}
exit 0
