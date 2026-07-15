# Regression test for the FastKeywords quick-reject gate in EQ1Parser.cs
# (OnBeforeLogLineRead -> ContainsAnyFastKeyword).
#
# Bug: damage-shield lines read "... for N points of non-melee damage." The word
# "non-melee" sits between "points of" and "damage", so the "points of damage"
# fast keyword does NOT match, and no other fast keyword matched either. The line
# was dropped before the Damage Shield rule (rule 3d) could run, so thorns / damage
# shield damage was never attributed. Fix: add "non-melee damage" to FastKeywords.
#
# This test is self-contained (no external log file needed) and exits non-zero on
# failure so it can gate a build. It mirrors the C# FastKeywords list and the
# rule 3d Damage Shield regex.

$ErrorActionPreference = 'Stop'

# Must mirror FastKeywords in EQ1Parser.cs (post-fix).
$FastKeywords = @(
  "points of damage", "damage by", "has taken", "but ",
  "healed", "mend your wounds", "rune for", "have entered",
  "slain", "magical skin absorbs", "resisted", "died", "attention",
  "hit by non-melee", "non-melee damage"
)

# ContainsAnyFastKeyword equivalent (Ordinal substring match, as in C#).
function Test-ContainsFastKeyword([string]$body) {
  foreach ($k in $FastKeywords) { if ($body.Contains($k)) { return $true } }
  return $false
}

# Rule 3d Damage Shield pattern (identical to EQ1Parser.cs / test_patterns.ps1).
$DamageShield = "^(?<vic>.+?) (?:is|are) (?<verb>\w+) by (?:(?<atk>.+?)'s|YOUR) (?<src>[\w ]+?) for (?<n>[\d,]+) points? of non-melee damage[.!](?:\s*\((?<spec>[^)]+)\))?$"

$fails = 0
function Assert([bool]$cond, [string]$msg) {
  if ($cond) { Write-Host "  PASS: $msg" }
  else       { Write-Host "  FAIL: $msg" -ForegroundColor Red; $script:fails++ }
}

# --- Case 1: player's own damage shield (YOUR thorns) -----------------------
$line1 = "An elemental warrior is pierced by YOUR thorns for 38 points of non-melee damage."
Write-Host "Case 1: YOUR thorns"
Assert (Test-ContainsFastKeyword $line1) "line survives the FastKeywords gate"
$m1 = [regex]::Match($line1, $DamageShield)
Assert ($m1.Success) "rule 3d Damage Shield regex matches"
# atk group is empty on the YOUR branch => attribution falls back to the player.
Assert (-not $m1.Groups['atk'].Success) "attacker attributed to player (atk group empty on YOUR branch)"
Assert ($m1.Groups['src'].Value -eq 'thorns') "damage source parsed as 'thorns'"
Assert ($m1.Groups['n'].Value -eq '38') "damage amount parsed as 38"

# --- Case 2: another entity's damage shield (mob's thorns) ------------------
$line2 = "An elemental warrior is pierced by a spiky toad's thorns for 38 points of non-melee damage."
Write-Host "Case 2: a mob's thorns"
Assert (Test-ContainsFastKeyword $line2) "line survives the FastKeywords gate"
$m2 = [regex]::Match($line2, $DamageShield)
Assert ($m2.Success) "rule 3d Damage Shield regex matches"
Assert ($m2.Groups['atk'].Value -eq 'a spiky toad') "attacker attributed to 'a spiky toad'"

# --- Case 3: regression guard -----------------------------------------------
# Prove the gate is what mattered: without "non-melee damage" the line is dropped.
Write-Host "Case 3: regression guard (pre-fix keyword set drops the line)"
$oldKeywords = $FastKeywords | Where-Object { $_ -ne 'non-melee damage' }
$droppedPreFix = -not ($oldKeywords | Where-Object { $line1.Contains($_) })
Assert $droppedPreFix "pre-fix keyword set would have dropped the YOUR-thorns line (documents the bug)"

Write-Host ""
if ($fails -eq 0) { Write-Host "ALL TESTS PASSED"; exit 0 }
else              { Write-Host "$fails TEST(S) FAILED" -ForegroundColor Red; exit 1 }
