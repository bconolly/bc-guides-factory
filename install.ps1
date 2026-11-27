<#
Lightweight installer for the BC Guides harness (Windows PowerShell and PowerShell 7).
Usage: .\install.ps1 [-Target <folder>] [-Reconfigure | -Upgrade] [-Commit | -NoCommit]     (default: current folder)
Copies template\ into the target without overwriting anything, looks at the
codebase, asks a few questions and records the answers in CLAUDE.md.
If CLAUDE.md already has the installer's "## Project" section (the heading and its
"The commands above override" line, outside code fences) the project is set up: the
questions are skipped and the answers kept. -Reconfigure asks again and replaces only
the lines the installer wrote in that section.
In a git repo, after asking (Enter means yes), it commits only the new files it wrote, in as many
commits as it takes to fit the 400 line limit (grouped by folder, packed by size), and checks the commits are still there afterwards.
-Commit skips the question, -NoCommit skips the whole step. It never uses --no-verify.
The installer also records a base in .claude/harness-base/ (a copy of the template CLAUDE.md and manifest.sha256, the sha256 of
each template file it wrote under .claude/, .github/scripts/ and ci.yml). It is committed with the other files.
-Upgrade brings a set-up project up to the current template (the same as install.sh --upgrade). Run it in your own terminal, not
inside Claude Code. Files under .claude/, .github/scripts/ and ci.yml: equal to the new template, unchanged; equal to the base,
so never edited, replaced after a copy to .harness-backup/<timestamp>/; edited by you (or not in the manifest) and the template
has moved since the base, kept, with the new version in <backup>/incoming/; removed by you, left out. Files new to the template
are added, other template files (docs/ and so on) only when missing, and files that are not in the template are never touched.
The stack comes from the "- Stack:" line in the Project section. Writes go through a temp file and a move.
The answer parameters skip their prompts (used by the tests).
#>
[CmdletBinding()]
param(
  [string]$Target = '.',
  [switch]$Reconfigure, [switch]$Upgrade, [switch]$Commit, [switch]$NoCommit,
  [string]$CommitAnswer,
  [string]$Name, [string]$Purpose, [string]$Stack,
  [string]$TestCommand, [string]$LintCommand, [string]$Deploy
)
$ErrorActionPreference = 'Stop'
$bound = $PSBoundParameters
if ($Upgrade -and $Reconfigure) { throw '-Upgrade and -Reconfigure cannot be used together.' }

$Src = Join-Path $PSScriptRoot 'template'
if (-not (Test-Path -LiteralPath $Target -PathType Container)) { throw "Target folder not found: $Target" }
$Target = (Resolve-Path -LiteralPath $Target).Path
$claude = Join-Path $Target 'CLAUDE.md'
function Exists($p) { try { [void][IO.File]::GetAttributes($p); $true } catch { $false } }
function IsLink($p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; ($null -ne $i) -and (($i.LinkType -eq 'SymbolicLink') -or ($i.LinkType -eq 'Junction')) }
$ord = [StringComparison]::Ordinal
# The helper must not be called Git: PowerShell would call the function, not git.exe.
$gitExe = (Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
function Lit($paths) { @($paths | ForEach-Object { ":(literal)$_" }) }
# git writes progress to stderr, which would stop this script under -ErrorAction Stop in Windows PowerShell 5.1.
function Invoke-Git([string[]]$GitArgs) {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $o = & $gitExe -C $Target -c core.fsmonitor=false -c core.quotepath=off @GitArgs 2>&1; $script:gitExit = $LASTEXITCODE; $o } finally { $ErrorActionPreference = $old }
}
# --- Base record: .claude/harness-base/ holds a copy of the template CLAUDE.md and a manifest (sha256, two spaces, path) of the
# replace-set files as the installer last wrote them. -Upgrade uses it to tell the owner's edits from old template text.
$baseRel = '.claude/harness-base'
$curTmp = ''; $mf = $null
$utf8 = New-Object System.Text.UTF8Encoding $false
$tmplRel = @(Get-ChildItem -LiteralPath $Src -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Src.Length).TrimStart('\', '/') -replace '\\', '/' })
[Array]::Sort($tmplRel, [StringComparer]::Ordinal)
function Get-BytesSha([byte[]]$bytes) {
  $sha = [Security.Cryptography.SHA256]::Create()
  try { ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}
function Get-Sha([string]$p) { Get-BytesSha ([IO.File]::ReadAllBytes($p)) }
function RelTo([string]$p) { $p.Substring($Target.Length).TrimStart('\', '/') -replace '\\', '/' }
# Text that came from a file is printed without control characters (no escape sequences reach the terminal). Newlines stay.
function Clean([string]$s) { [regex]::Replace($s, '[\x00-\x09\x0B-\x1F\x7F]', '') }
# CLAUDE.md and the base are read byte for byte (Latin-1 maps every byte to one character), so the merge cannot change a character it does not touch.
$latin1 = [Text.Encoding]::GetEncoding(28591)
function Read-Lines([string]$p) {
  $t = $latin1.GetString([IO.File]::ReadAllBytes($p))
  if ($t.Length -eq 0) { return , @() }
  $a = @($t -split "`n")
  if ($t.EndsWith("`n", $ord)) { $a = @($a[0..($a.Length - 2)]) }
  , $a
}
function IsPlain([string]$p) { (Test-Path -LiteralPath $p -PathType Leaf) -and -not (IsLink $p) }
function ParentIsLink([string]$rel) {
  $par = $Target
  foreach ($sg in ((Split-Path -Parent $rel) -split '[\\/]')) { if (-not $sg) { continue }; $par = Join-Path $par $sg; if (IsLink $par) { return $true } }
  $false
}
# Replace set: the template files under .claude/ and .github/scripts/, and ci.yml. Everything else is copied only if missing.
function InReplaceSet([string]$rel) {
  if ($rel.StartsWith("$baseRel/", $ord)) { return $false }
  $rel.StartsWith('.claude/', $ord) -or $rel.StartsWith('.github/scripts/', $ord) -or ($rel -ceq '.github/workflows/ci.yml')
}
# The hash the manifest recorded for a path (empty when there is none).
function Get-MfHash([string]$rel) {
  if ($null -eq $script:mf) {
    $script:mf = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    $p = Join-Path $Target "$baseRel/manifest.sha256"
    if (IsPlain $p) {
      foreach ($ln in [IO.File]::ReadAllLines($p)) {
        $ln = $ln.TrimEnd("`r")
        if (($ln.Length -gt 66) -and -not $script:mf.ContainsKey($ln.Substring(66))) { $script:mf[$ln.Substring(66)] = $ln.Substring(0, 64) }
      }
    }
  }
  if ($script:mf.ContainsKey($rel)) { $script:mf[$rel] } else { '' }
}
# Temp files sit beside the file they replace, with a random name, created exclusively, then moved over it, so a link swapped in
# meanwhile is replaced, not written through. $script:curTmp names the one in flight, for cleanup.
function New-TmpName([string]$dest) { "$dest.harness-tmp." + [Guid]::NewGuid().ToString('N').Substring(0, 8) }
function Move-IntoPlace([string]$tmp, [string]$dest) {
  try {
    if (Exists $dest) { [IO.File]::Replace($tmp, $dest, $null) } else { [IO.File]::Move($tmp, $dest) }
  } catch { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; $script:curTmp = ''; throw "Could not write $(RelTo $dest)." }
  $script:curTmp = ''
}
# Writes the bytes to $Target/$rel through a temp file, unless the file already holds them.
function Put-Bytes([byte[]]$bytes, [string]$rel) {
  $dest = Join-Path $Target $rel
  if ((IsPlain $dest) -and ((Get-BytesSha $bytes) -ceq (Get-Sha $dest))) { return }
  if ((IsLink $dest) -or (Test-Path -LiteralPath $dest -PathType Container) -or (ParentIsLink $rel)) { Write-Host "  skipped $rel (a symbolic link or a folder is in the way)"; return }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  $tmp = New-TmpName $dest; $script:curTmp = $tmp
  $fs = [IO.File]::Open($tmp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
  try { $fs.Write($bytes, 0, $bytes.Length) } finally { $fs.Dispose() }
  Move-IntoPlace $tmp $dest
  Write-Host "  wrote $rel"; $script:written += $rel
}
# A manifest line for each replace-set file that now equals the template (the template's hash), else the old line if there was
# one (an owner's edited copy is never recorded). A ci.yml equal to the template is recorded whatever the stack says. Then the
# template CLAUDE.md as the base. $manifestOnly: a plain re-run, which did not merge CLAUDE.md, so the base CLAUDE.md stays.
function Write-Base([bool]$manifestOnly = $false) {
  $lines = New-Object System.Collections.Generic.List[string]
  foreach ($rel in $tmplRel) {
    if (-not (InReplaceSet $rel)) { continue }
    $from = Join-Path $Src $rel; $dest = Join-Path $Target $rel
    if ((IsPlain $dest) -and ((Get-Sha $from) -ceq (Get-Sha $dest))) { $h = Get-Sha $from } else { $h = Get-MfHash $rel }
    if ($h) { $lines.Add("$h  $rel") }
  }
  $arr = @($lines); [Array]::Sort($arr, [StringComparer]::Ordinal)
  $text = if ($arr.Count -gt 0) { ($arr -join "`n") + "`n" } else { '' }
  Put-Bytes ($utf8.GetBytes($text)) "$baseRel/manifest.sha256"
  if (-not $manifestOnly) { Put-Bytes ([IO.File]::ReadAllBytes((Join-Path $Src 'CLAUDE.md'))) "$baseRel/CLAUDE.md" }
}
# True when the recorded base can be trusted: both files are real, non-empty files, no link is in the way, and the base CLAUDE.md has a heading.
function Test-BaseOk {
  $m = Join-Path $Target "$baseRel/manifest.sha256"; $c = Join-Path $Target "$baseRel/CLAUDE.md"
  if (-not ((IsPlain $m) -and (IsPlain $c))) { return $false }
  if (((Get-Item -LiteralPath $c -Force).Length -eq 0) -or (ParentIsLink "$baseRel/manifest.sha256")) { return $false }
  # A base with no "## " line outside a code fence (blank, or just text) is no base either.
  $fence = $false
  foreach ($ln in [IO.File]::ReadAllLines($c)) {
    if ($ln.StartsWith('```', $ord)) { $fence = -not $fence }
    elseif ((-not $fence) -and $ln.StartsWith('## ', $ord)) { return $true }
  }
  $false
}
$setupDone = $false
# Set up means: the first "## Project" section outside a code fence holds the installer's marker line.
if (Test-Path -LiteralPath $claude -PathType Leaf) {
  $f = $false; $seen = $false; $insec = $false; $m = $false
  foreach ($l in [IO.File]::ReadAllLines($claude)) {
    if ($l.StartsWith('```', $ord)) { $f = -not $f; continue }
    if ($f) { continue }
    if ($l.StartsWith('## ', $ord)) { $insec = (-not $seen) -and ($l -ceq '## Project'); if ($insec) { $seen = $true } }
    elseif ($insec -and $l.StartsWith('- The commands above override the default', $ord)) { $m = $true }
  }
  $setupDone = $seen -and $m
}

if ($setupDone -and $Reconfigure -and (IsLink $claude)) { throw 'CLAUDE.md is a symbolic link. Edit the real file by hand, or point -Reconfigure at the folder that holds it.' }
if ($Upgrade) {
  if (-not $setupDone) { throw 'Not set up yet. Run the installer without -Upgrade first.' }
  if (IsLink $claude) { throw 'CLAUDE.md is a symbolic link. Merge the template into the real file by hand. Nothing was changed.' }
  if ($env:CLAUDECODE) { throw 'Run -Upgrade from your own terminal, not inside Claude Code. The plan gate refuses edits to .claude/ once a plan exists. Nothing was changed.' }
}

# --- Discovery (read-only) ---
$stack = 'Rust'; $testCmd = 'cargo nextest run --workspace'; $lintCmd = 'cargo clippy --workspace --all-targets -- -D warnings'
function Has($p) { Test-Path -LiteralPath (Join-Path $Target $p) }
if (Has 'Cargo.toml') { }
elseif (Has 'package.json') { $stack = 'Node'; $testCmd = 'npm test'; $lintCmd = 'npm run lint' }
elseif ((Has 'pyproject.toml') -or (Has 'requirements.txt')) { $stack = 'Python'; $testCmd = 'pytest'; $lintCmd = 'ruff check .' }
elseif (Has 'go.mod') { $stack = 'Go'; $testCmd = 'go test ./...'; $lintCmd = 'go vet ./...' }
$found = @()
if (Has '.git') { $found += 'git' }
if (Has 'web') { $found += 'web/' }
if (Has 'wrangler.toml') { $found += 'wrangler.toml' }
if (Has '.github/workflows') { $found += 'CI' }
# An upgrade trusts the "- Stack:" line the owner confirmed in the Project section (outside code fences) over file detection.
$stackSrc = ''
if ($Upgrade) {
  $rec = ''; $f = $false; $seen = $false; $insec = $false
  foreach ($l in [IO.File]::ReadAllLines($claude)) {
    if ($l.StartsWith('```', $ord)) { $f = -not $f; continue }
    if ($f) { continue }
    if ($l.StartsWith('## ', $ord)) { $insec = (-not $seen) -and ($l -ceq '## Project'); if ($insec) { $seen = $true }; continue }
    if ($insec -and $l.StartsWith('- Stack:', $ord)) { $rec = $l.Substring(8).Trim(' ', "`t"); break }
  }
  if ($rec) {
    $stack = Clean $rec; if ($stack.ToLowerInvariant() -ceq 'rust') { $stack = 'Rust' }
    $stackSrc = ' (from the Project section of CLAUDE.md)'
  }
}
Write-Host "Looking at $Target"
if ($Upgrade) { Write-Host "  Stack: $stack$stackSrc" } else { Write-Host "  Detected stack: $stack" }
Write-Host ("  Also found: " + $(if ($found) { $found -join ' ' } else { 'nothing else' }))

# --- Upgrade: replace stale harness files, never touch the owner's own ---
$rep = New-Object System.Collections.Generic.List[string]; $add = New-Object System.Collections.Generic.List[string]
$keepEd = New-Object System.Collections.Generic.List[string]; $leftOut = New-Object System.Collections.Generic.List[string]
$upg = New-Object System.Collections.Generic.List[string]; $repDone = New-Object System.Collections.Generic.List[string]; $addDone = New-Object System.Collections.Generic.List[string]
$unchanged = 0; $backup = ''; $backupIgnored = $false; $basePresent = $false; $upChanged = $false
# True for a Rust project: the recorded Stack mentions Rust, the base recorded ci.yml, or the project's own ci.yml runs cargo.
function Test-StackRust {
  # Word match, so "Trustless" is not Rust. The small remaining risk: a stack like "Node (no Rust)" still counts as Rust.
  if ([regex]::IsMatch($stack, '(?<![A-Za-z0-9_])rust(?![A-Za-z0-9_])', [Text.RegularExpressions.RegexOptions]::IgnoreCase)) { return $true }
  if ($basePresent -and (Get-MfHash '.github/workflows/ci.yml')) { return $true }
  $ci = Join-Path $Target '.github/workflows/ci.yml'
  [bool]((IsPlain $ci) -and (Select-String -LiteralPath $ci -Pattern 'cargo' -SimpleMatch -CaseSensitive -Quiet))
}
# The first folder on the way to $rel that is really a regular file (a write there could never work), or ''.
function Get-ParentFile([string]$rel) {
  $par = $Target
  foreach ($sg in ((Split-Path -Parent $rel) -split '[\\/]')) {
    if (-not $sg) { continue }
    $par = Join-Path $par $sg
    if ((Exists $par) -and -not (Test-Path -LiteralPath $par -PathType Container)) { return (RelTo $par) }
  }
  ''
}
# Sorts every template file into replace (the owner never edited it), add, keep (edited, or not in the manifest), left out
# (in the manifest but removed) or unchanged. Writes nothing.
function Get-UpPlan {
  $rust = Test-StackRust
  foreach ($rel in $tmplRel) {
    $from = Join-Path $Src $rel; $dest = Join-Path $Target $rel
    if ((-not $rust) -and (($rel -ceq 'rust-toolchain.toml') -or ($rel -ceq '.github/workflows/ci.yml'))) { Write-Host "  skipped $rel (Rust only)"; continue }
    if ($rel -ceq 'CLAUDE.md') { continue }
    if (ParentIsLink $rel) { Write-Host "  skipped $rel (a parent folder is a symbolic link)"; $script:unchanged++; continue }
    if (IsLink $dest) { Write-Host "  skipped $rel (is a symbolic link)"; $script:unchanged++; continue }
    $bad = Get-ParentFile $rel
    if ($bad) { throw "$bad is a file, not a folder, so $rel cannot be written there. Nothing was changed." }
    if (-not (Exists $dest)) {
      # In the manifest but gone: the owner removed it on purpose. Not in the manifest: new to the template.
      if ($basePresent -and (InReplaceSet $rel) -and (Get-MfHash $rel)) { $leftOut.Add($rel) } else { $add.Add($rel) }
    } elseif ((InReplaceSet $rel) -and (Test-Path -LiteralPath $dest -PathType Leaf) -and ((Get-Sha $from) -cne (Get-Sha $dest))) {
      if (-not $basePresent) { $rep.Add($rel); continue }   # no base: edits cannot be told from old template text
      $bh = Get-MfHash $rel
      # The template side equals the base: it has not moved, so whatever is there is the owner's and there is nothing to bring.
      # Equal to the base on the owner side: they never edited it and the template moved on. Anything else is theirs.
      if ($bh -and ((Get-Sha $from) -ceq $bh)) { $script:unchanged++ }
      elseif ($bh -and ((Get-Sha $dest) -ceq $bh)) { $rep.Add($rel) }
      else { $keepEd.Add($rel) }
    } else { $script:unchanged++ }
  }
}
# In a git repo, adds the pattern to .git/info/exclude (not the owner's .gitignore) unless it is there. Never writes through a
# link. True when git ignores the pattern after this, false when it could not be done (not a repo, a link, no write access).
function Add-GitExclude([string]$pat) {
  if (-not $gitExe) { return $false }
  $r = Invoke-Git @('rev-parse', '--is-inside-work-tree')
  if (($script:gitExit -ne 0) -or ("$r".Trim() -ne 'true')) { return $false }
  $ex = ("$(Invoke-Git @('rev-parse', '--git-path', 'info/exclude'))").Trim()
  if (($script:gitExit -ne 0) -or (-not $ex)) { return $false }
  if (-not [IO.Path]::IsPathRooted($ex)) { $ex = Join-Path $Target $ex }
  if (IsLink $ex) { Write-Host "  $ex is a symbolic link, so $pat was not added to it."; return $false }
  $cur = ''
  if (Test-Path -LiteralPath $ex -PathType Leaf) { $cur = [IO.File]::ReadAllText($ex); if ($cur.Split("`n") -ccontains $pat) { return $true } }
  try {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ex) | Out-Null
    $lead = if (($cur.Length -gt 0) -and -not $cur.EndsWith("`n", $ord)) { "`n" } else { '' }
    [IO.File]::AppendAllText($ex, "$lead$pat`n", $utf8)
  } catch { return $false }
  Write-Host "Added $pat to $ex so git ignores it."
  $true
}
# The backups are kept out of git: an entry in info/exclude and a .gitignore inside (created exclusively, never through a link).
function Set-BackupIgnore {
  if (-not (Add-GitExclude '.harness-backup/')) { return }
  $gi = Join-Path $Target '.harness-backup/.gitignore'
  if (-not (Exists $gi) -and -not (IsLink $gi)) {
    try { $fs = [IO.File]::Open($gi, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write); try { $fs.Write([byte[]](42, 10), 0, 2) } finally { $fs.Dispose() } } catch { }
  }
  $script:backupIgnored = $true
}
# Copies a file that will change to <backup>/<path> before anything is replaced. Each source is looked at again just before its copy.
function Copy-ToBackup([string]$rel) {
  $from = Join-Path $Target $rel
  $gone = "$rel changed while the upgrade ran (it is no longer a plain file). Nothing was changed."
  if ((-not (IsPlain $from)) -or (ParentIsLink $rel)) { throw $gone }
  $to = Join-Path $script:backup $rel
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
  [IO.File]::Copy($from, $to, $false)
  if ((IsLink $from) -or (IsLink $to) -or -not (Test-Path -LiteralPath $to -PathType Leaf)) { throw $gone }
}
# Copies each file that will change to .harness-backup/<timestamp>/<path>, and the incoming template version of each file the owner
# edited (kept) to <backup>/incoming/<path>.
function New-UpBackup {
  $script:backup = ''
  if (($upg.Count -eq 0) -and ($keepEd.Count -eq 0)) { return }
  $hb = Join-Path $Target '.harness-backup'
  if (IsLink $hb) { throw '.harness-backup is a symbolic link. Remove it and run -Upgrade again. Nothing was changed.' }
  New-Item -ItemType Directory -Force -Path $hb | Out-Null
  $ts = Get-Date -Format 'yyyyMMdd-HHmmss'; $bk = Join-Path $hb $ts; $n = 0
  while ($true) {
    try { New-Item -ItemType Directory -Path $bk -ErrorAction Stop | Out-Null; break }
    catch { $n++; if ($n -ge 1000) { throw 'Could not make a backup folder. Nothing was changed.' }; $bk = Join-Path $hb "$ts-$n" }
  }
  $script:backup = $bk
  # The folder may have been swapped for a link between the checks: look again now that the timestamped folder exists.
  if ((IsLink $hb) -or (IsLink $bk)) { throw '.harness-backup became a symbolic link. Nothing was changed.' }
  foreach ($rel in $upg) { Copy-ToBackup $rel }
  foreach ($rel in $keepEd) {
    $to = Join-Path $bk "incoming/$rel"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
    [IO.File]::Copy((Join-Path $Src $rel), $to, $false)
  }
  Write-Host "Backup of the old versions: $bk"
  Set-BackupIgnore
}
# Copies the template file to $Target/$rel through a temp file (the template's mode) and a move. False when a link or a folder is in the way.
function Put-File([string]$from, [string]$rel) {
  $dest = Join-Path $Target $rel
  if ((IsLink $dest) -or (Test-Path -LiteralPath $dest -PathType Container) -or (ParentIsLink $rel)) { Write-Host "  skipped $rel (a symbolic link or a folder is in the way)"; return $false }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  $tmp = New-TmpName $dest; $script:curTmp = $tmp
  try { [IO.File]::Copy($from, $tmp, $false) } catch { $script:curTmp = ''; throw "Could not write $rel." }
  if ((IsLink $tmp) -or -not (Test-Path -LiteralPath $tmp -PathType Leaf)) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; $script:curTmp = ''; throw "Could not write $rel." }
  Move-IntoPlace $tmp $dest
  $true
}
# How many lines differ between two files (lines only in one of them), found with a longest common subsequence.
# Read-Lines wraps its result in an array so an empty or one line file stays an array: assign it, never wrap it in @().
function Get-DiffCount([string]$pa, [string]$pb) {
  $x = Read-Lines $pa; $y = Read-Lines $pb
  $prev = New-Object 'int[]' ($y.Count + 1); $cur = New-Object 'int[]' ($y.Count + 1)
  for ($i = 1; $i -le $x.Count; $i++) {
    for ($j = 1; $j -le $y.Count; $j++) {
      if ($x[$i - 1] -ceq $y[$j - 1]) { $cur[$j] = $prev[$j - 1] + 1 }
      elseif ($prev[$j] -ge $cur[$j - 1]) { $cur[$j] = $prev[$j] }
      else { $cur[$j] = $cur[$j - 1] }
    }
    $t = $prev; $prev = $cur; $cur = $t
  }
  ($x.Count - $prev[$y.Count]) + ($y.Count - $prev[$y.Count])
}
function Invoke-UpApply {
  foreach ($rel in $rep) { if (Put-File (Join-Path $Src $rel) $rel) { Write-Host "  replaced $rel"; $script:written += $rel; $repDone.Add($rel) } }
  foreach ($rel in $add) { if (Put-File (Join-Path $Src $rel) $rel) { Write-Host "  added $rel"; $script:written += $rel; $addDone.Add($rel) } }
  foreach ($rel in $keepEd) {
    # Files that run or grant things also say how much differs (lines), so a small change can be told from a rewrite.
    $cnt = ''
    if ($rel.StartsWith('.claude/hooks/', $ord) -or $rel.StartsWith('.claude/agents/', $ord) -or ($rel -ceq '.claude/settings.json')) {
      $cnt = " ($(Get-DiffCount (Join-Path $Target $rel) (Join-Path $Src $rel)) lines differ)"
    }
    Write-Host "  kept $rel (differs from the recorded base)$cnt, new version in $backup/incoming/$rel"
  }
  foreach ($rel in $leftOut) { Write-Host "  left out $rel (you removed it)" }
}
function Write-UpReport {
  $sum = "Upgrade: $($repDone.Count) replaced, $($addDone.Count) added"
  if ($keepEd.Count -gt 0) { $sum += ", $($keepEd.Count) kept (differ from the recorded base)" }
  if ($leftOut.Count -gt 0) { $sum += ", $($leftOut.Count) left out (you removed them)" }
  Write-Host "$sum, $unchanged unchanged."
  if ($repDone.Count -gt 0) {
    if ($basePresent) { Write-Host "Files replaced because you had not changed them since the last install or upgrade. The old copies are in ${backup}:" }
    else { Write-Host "Files replaced because they differed from the new template (no base was recorded, so your edits cannot be told apart). If you edited any of these on purpose, your copy is in ${backup}:" }
    foreach ($rel in $repDone) { Write-Host "  $rel" }
  }
  if ($keepEd.Count -gt 0) { Write-Host "Kept because they differ from the recorded base (your edits, or no record of them). Compare each with the new version in $backup/incoming/ when you want the template's changes." }
  if ($backupIgnored) { Write-Host 'The backup folder is ignored by git and never committed. Delete it when you no longer need it.' }
  elseif ($backup) { Write-Host 'The backup folder is not committed. Delete it when you no longer need it, or add .harness-backup/ to your .gitignore.' }
  $cd = Join-Path $Target '.claude'; $n = 0
  if (Test-Path -LiteralPath $cd -PathType Container) {
    foreach ($fi in @(Get-ChildItem -LiteralPath $cd -Recurse -Force -File -ErrorAction SilentlyContinue)) {
      $r2 = RelTo $fi.FullName
      if ((-not $r2.StartsWith("$baseRel/", $ord)) -and ($tmplRel -cnotcontains $r2)) { $n++ }
    }
    if ($n -gt 0) { Write-Host "Note: $n files in .claude/ are not part of the template. They were left alone." }
  }
}
function Invoke-Upgrade {
  $script:basePresent = Test-BaseOk   # an empty base CLAUDE.md counts as no base
  Get-UpPlan
  foreach ($rel in $rep) { $upg.Add($rel) }   # paths the upgrade changed in files git may track
  New-UpBackup
  try { Invoke-UpApply; Write-Base }
  catch {
    # On any failure while files are being written: remove the temp file in flight and say where the old files are.
    if ($script:curTmp) { Remove-Item -LiteralPath $script:curTmp -Force -ErrorAction SilentlyContinue }
    $where = if ($backup) { $backup } else { '(no backup was made yet)' }
    Write-Host "Upgrade stopped part way. Your old files are in $where. Restore from there."
    throw
  }
  if (($written.Count -gt 0) -or ($keepEd.Count -gt 0)) { $script:upChanged = $true; Write-UpReport }
  else {
    Write-Host "Upgrade: 0 replaced, 0 added, $unchanged unchanged."
    if ($leftOut.Count -gt 0) { Write-Host "  $($leftOut.Count) left out (you removed them):"; foreach ($rel in $leftOut) { Write-Host "    $rel" } }
    Write-Host 'Already up to date.'
  }
}

# --- Copy without overwriting ---
$copied = 0; $kept = 0; $harness = $false; $written = @()
if ($Upgrade) { Invoke-Upgrade } else {
Get-ChildItem -LiteralPath $Src -Recurse -File -Force | ForEach-Object {
  $rel = $_.FullName.Substring($Src.Length).TrimStart('\', '/') -replace '\\', '/'
  if ($stack -ne 'Rust' -and ($rel -eq 'rust-toolchain.toml' -or $rel -eq '.github/workflows/ci.yml')) {
    Write-Host "  skipped $rel (Rust only)"; return
  }
  $dest = Join-Path $Target $rel
  if ($rel -eq 'CLAUDE.md' -and (Exists $dest) -and $setupDone) {
    Write-Host '  kept existing CLAUDE.md'; $script:kept++; return
  }
  if ($rel -eq 'CLAUDE.md' -and (Exists $dest)) {
    $h = Join-Path $Target 'CLAUDE.harness.md'
    if (Exists $h) { Write-Host '  kept your CLAUDE.md and the existing CLAUDE.harness.md (merge the template by hand)' }
    else { Copy-Item -LiteralPath $_.FullName -Destination $h; Write-Host '  kept your CLAUDE.md, saved template as CLAUDE.harness.md (merge it by hand)' }
    $script:kept++; $script:harness = $true; return
  }
  if (Exists $dest) { Write-Host "  kept existing $rel"; $script:kept++; return }
  # Never write through a symbolic link that stands in for a parent folder.
  $par = $Target; $link = $false
  foreach ($sg in ((Split-Path -Parent $rel) -split '[\\/]')) { if (-not $sg) { continue }; $par = Join-Path $par $sg; if (IsLink $par) { $link = $true } }
  if ($link) { Write-Host "  skipped $rel (a parent folder is a symbolic link)"; $script:kept++; return }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  Copy-Item -LiteralPath $_.FullName -Destination $dest
  $script:copied++; $script:written += $rel
}
Write-Host "Copied $copied files, kept $kept existing."

# --- Questions (Enter accepts the default) ---
function Ask($key, $label, $default) {
  if ($bound.ContainsKey($key)) { $v = $bound[$key]; if ([string]::IsNullOrEmpty($v)) { $v = $default } }
  else { $v = Read-Host "$label [$default]"; if ([string]::IsNullOrWhiteSpace($v)) { $v = $default } }
  $v -replace '[\x00-\x1f\x7f]', ''
}
if ($setupDone -and -not $Reconfigure) {
  Write-Host ''; Write-Host 'Already set up (CLAUDE.md has a Project section). Keeping your answers. Run with -Reconfigure to answer the questions again.'
} else {
  Write-Host ''; Write-Host 'A few questions to fill in CLAUDE.md (Enter accepts the default).'
  $name    = Ask 'Name' 'Project name' (Split-Path -Leaf $Target)
  $purpose = Ask 'Purpose' 'One line: what does it do and for whom' 'to be filled in'
  $stack   = Ask 'Stack' 'Stack' $stack
  $testCmd = Ask 'TestCommand' 'Test command' $testCmd
  $lintCmd = Ask 'LintCommand' 'Lint command' $lintCmd
  $deploy  = Ask 'Deploy' 'Where does it deploy' 'not decided'

  # --- Record answers ---
  $block = @(
    '', '## Project', "- Name: $name", "- Purpose: $purpose", "- Stack: $stack",
    "- Test command: $testCmd", "- Lint command: $lintCmd", "- Deploy: $deploy",
    '- The commands above override the default Rust commands in "Always".'
  ) -join "`n"
  if ($harness -or -not (Test-Path -LiteralPath $claude)) {
    Write-Host 'Your CLAUDE.md was kept, so add this to it by hand:'; Write-Host $block
  } elseif ($setupDone) {
    if (IsLink $claude) { throw 'CLAUDE.md is a symbolic link. Edit the real file by hand.' }
    # Replace the first Project section outside a code fence. Only the lines the installer wrote
    # (the answers and the "commands above" line) are dropped; the user's own lines stay.
    $text = [IO.File]::ReadAllText($claude)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $blockLines = @($block -split "`n" | Select-Object -Skip 1)
    $out = New-Object System.Collections.Generic.List[string]; $skip = $false; $done = $false; $fence = $false
    foreach ($l in ($text -split "`r?`n")) {
      if ($l.StartsWith('```', $ord)) { $fence = -not $fence }
      if (-not $done -and -not $fence -and $l -ceq '## Project') { foreach ($b in $blockLines) { $out.Add($b) }; $done = $true; $skip = $true; continue }
      if ($skip -and $l.StartsWith('## ', $ord)) { $skip = $false }
      if ($skip -and ($l -cmatch '^- (Name|Purpose|Stack|Test command|Lint command|Deploy): ' -or $l.StartsWith('- The commands above override', $ord))) { continue }
      $out.Add($l)
    }
    [IO.File]::WriteAllText($claude, ($out -join $nl), (New-Object System.Text.UTF8Encoding $false))
    Write-Host 'Replaced the answers in the Project section of CLAUDE.md.'
  } else {
    $existing = [IO.File]::ReadAllText($claude)
    $nl = if ($existing.Contains("`r`n")) { "`r`n" } else { "`n" }
    [IO.File]::AppendAllText($claude, (($block -split "`n") -join $nl) + $nl, (New-Object System.Text.UTF8Encoding $false))
    Write-Host 'Recorded answers in CLAUDE.md.'
  }
}
# The base record, on a first install (not when -Reconfigure just changes the answers). A plain re-run of a set-up project
# that has a base only records the template files it just copied (the manifest), and leaves the base CLAUDE.md alone.
if ((-not $Reconfigure) -and (-not $setupDone)) { Write-Base }
elseif ((-not $Reconfigure) -and (Test-BaseOk)) { Write-Base $true }
}
# --- Commit what the installer wrote ---
# Only new files the installer wrote, with explicit paths (never git add -A), in as many commits as the
# 400 line limit needs. Files are grouped (agents and .github, skills, hooks and settings, the rest) and
# packed in that order by their line count, with a new commit at each group, so growing the template adds
# a commit instead of breaking CI.
# Hooks always run (no --no-verify). A refused commit, a hook that adds other files, or a commit
# that is undone afterwards is reported plainly. fsmonitor is off for these git calls.
# Paths get git's ":(literal)" prefix. The GIT_LITERAL_PATHSPECS variable is not used, because it would
# stay set in the user's PowerShell session and git passes it on to the user's own hooks.
# The helper must not be called Git: PowerShell would call the function, not git.exe.
# Mirrors template/.github/scripts/check-commit-size.sh: lock files, the vendored security-audit skill and
# binary files count as 0 lines. Anything else counts its lines (a new file is all additions).
$limit = 400
$lockRe = '(^|/)(Cargo\.lock|package-lock\.json|yarn\.lock|pnpm-lock\.yaml|npm-shrinkwrap\.json|bun\.lock|bun\.lockb)$'
function Get-Weight([string]$p) {
  # CI excludes the skill by its path from the repo top, so only when the target is the repo root.
  if ((-not $prefix) -and $p -like '.claude/skills/security-audit/*') { return 0 }
  if ($p -cmatch $lockRe) { return 0 }
  $full = Join-Path $Target $p
  # Like git: binary means a NUL byte in the first 8000 bytes.
  $fs = [IO.File]::OpenRead($full)
  try { $buf = New-Object byte[] 8000; $got = $fs.Read($buf, 0, 8000) } finally { $fs.Dispose() }
  if ($got -gt 0 -and [Array]::IndexOf($buf, [byte]0, 0, $got) -ge 0) { return 0 }
  @([IO.File]::ReadAllLines($full)).Count
}
function Get-Group([string]$p) {
  if ($p -like '.claude/agents/*' -or $p -like '.github/*') { 1 }
  elseif ($p -like '.claude/skills/*') { 2 }
  elseif ($p -like '.claude/hooks/*' -or $p -eq '.claude/settings.json') { 3 }
  else { 4 }
}
$committed = $false; $commitMsg = ''; $inGit = $false; $anyCommit = 0
if ((-not $NoCommit) -and $written.Count -gt 0 -and $gitExe) {
  $r = Invoke-Git @('rev-parse', '--is-inside-work-tree')
  $inGit = ($script:gitExit -eq 0) -and ("$r".Trim() -eq 'true')
}
if ($inGit) {
  $files = @()
  foreach ($p in $written) {
    # check-ignore does not accept pathspec magic. The paths are the installer's own plain names.
    Invoke-Git @('check-ignore', '-q', '--', $p) | Out-Null; $ignored = ($script:gitExit -eq 0)
    if ($ignored) { Write-Host "  not committing $p (your .gitignore ignores it)"; continue }
    Invoke-Git @('ls-files', '--error-unmatch', '--', ":(literal)$p") | Out-Null
    if ($script:gitExit -eq 0) { Write-Host "  not committing $p (git already tracks that path)"; continue }
    $files += $p
  }
  $secretRe = '-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|(^|[^A-Za-z0-9_-])sk-[A-Za-z0-9_-]{20,}'
  $hit = ''
  foreach ($p in $files) { if (Select-String -LiteralPath (Join-Path $Target $p) -Pattern $secretRe -CaseSensitive -Quiet) { $hit = $p; break } }
  if ($files.Count -eq 0) { }
  elseif ($hit) { $commitMsg = "Did not commit: $hit looks like it holds a secret. Check it, then commit by hand." }
  else {
    Invoke-Git @('diff', '--cached', '--quiet') | Out-Null
    if ($script:gitExit -ne 0) { $commitMsg = 'Did not commit: you have staged changes, and the installer leaves them alone. Commit or unstage them first.' }
    else {
      $go = $false
      if ($Commit) { $go = $true }
      else {
        $ans = $null
        if ($PSBoundParameters.ContainsKey('CommitAnswer')) { $ans = $CommitAnswer }
        elseif (-not [Console]::IsInputRedirected) {
          $top = ("$(Invoke-Git @('rev-parse', '--show-toplevel'))").Trim()
          try { $ans = Read-Host "Commit these $($files.Count) new files now, to the repo at $top (only these, nothing else)? [Y/n]" } catch { $ans = $null }
        }
        # No answer at all (input closed or redirected) means no.
        if ($null -ne $ans -and $ans -match '^(|y|yes)$') { $go = $true }
      }
      if ($go) {
        $ok = $true; $made = 0; $doneFiles = @(); $extra = ''; $err = ''; $prefix = ("$(Invoke-Git @('rev-parse', '--show-prefix'))").Trim()
        # Ordinal sort inside each group, so the split is the same on every system (the bash installer uses LC_ALL=C sort).
        $sorted = @($files); [Array]::Sort($sorted, [StringComparer]::Ordinal)
        $ordered = @(1..4 | ForEach-Object { $g = $_; $sorted | Where-Object { (Get-Group $_) -eq $g } })
        $partOf = @(); $nparts = 1; $used = 0; $lastGr = 0
        foreach ($p in $ordered) {
          $w = Get-Weight $p; $gr = Get-Group $p
          # A new commit starts at each group and whenever the next file would push this one over the limit.
          if (($lastGr -ne 0) -and (($gr -ne $lastGr) -or (($used -gt 0) -and (($used + $w) -gt $limit)))) { $nparts++; $used = 0 }
          $lastGr = $gr; $partOf += $nparts; $used += $w
          if ($w -gt $limit) { Write-Host "  warning: $p is $w lines on its own, over the $limit line limit of the CI size check" }
        }
        foreach ($part in 1..$nparts) {
          $sel = @(for ($i = 0; $i -lt $ordered.Count; $i++) { if ($partOf[$i] -eq $part) { $ordered[$i] } })
          if ($sel.Count -eq 0) { continue }
          $o1 = Invoke-Git (@('add', '--') + (Lit $sel))
          $rc = $script:gitExit; $o2 = ''
          if ($rc -eq 0) { $o2 = Invoke-Git (@('commit', '-q', '-m', "Add BC Guides harness (part $part of $nparts)", '--') + (Lit $sel)); $rc = $script:gitExit }
          if ($rc -eq 0) {
            $made++; $doneFiles += $sel
            # A hook can change which files the commit holds. Compare with what we meant to commit.
            # diff-tree prints paths from the top of the repo, so the target's own prefix is added to ours.
            $got = @(Invoke-Git @('diff-tree', '--root', '--no-commit-id', '--name-only', '-r', 'HEAD') | Where-Object { $_ -is [string] } | Sort-Object)
            $want = @($sel | ForEach-Object { "$prefix$_" } | Sort-Object)
            if (($got -join '|') -ne ($want -join '|')) { $extra += " $part" }
          } else { $ok = $false; $err = ((@($o1) + @($o2)) | ForEach-Object { "$_" }) -join ' '; break }
        }
        $anyCommit = $made
        $todo = @($files | Where-Object { $doneFiles -notcontains $_ })
        if (-not $ok) {
          if ($todo.Count -gt 0) { Invoke-Git (@('reset', '-q', '--') + (Lit $todo)) | Out-Null }
          if ($made -gt 0) { $commitMsg = "Part of the commit is done and part is not. $made of $nparts commits were made. Git refused the next one, so $($todo.Count) files are in your folder and not staged. Nothing was bypassed." }
          else { $commitMsg = 'Could not commit. The files are in your folder and are not staged. Nothing was bypassed.' }
          if ($err) { $commitMsg += " Git said: $err" }
          $commitMsg += ' Commit the rest by hand.'
        } else {
          # A hook or another tool can undo a commit after it was made. Check before saying it worked.
          $gone = $false
          foreach ($p in $files) { Invoke-Git @('cat-file', '-e', "HEAD:./$p") | Out-Null; if ($script:gitExit -ne 0) { $gone = $true } }
          if ($gone) {
            Invoke-Git (@('reset', '-q', '--') + (Lit $files)) | Out-Null
            $commitMsg = "The commit was made but is no longer there: something undid it (a hook or another tool). The files are still in your folder and are not staged. Nothing was bypassed. Commit them by hand, or follow your project's review rules for these paths."
          } elseif ($extra) { $commitMsg = "A hook changed which files the commits hold (commits$extra, of $made made). Review HEAD before you push." }
          else { $committed = $true; Write-Host "Committed $($files.Count) new files in $made commit(s). Git hooks ran as normal. Your other changes were not touched." }
        }
      }
    }
  }
  if ($commitMsg) { Write-Host $commitMsg }
}
if ((-not $committed) -and ($anyCommit -eq 0) -and (Test-Path -LiteralPath (Join-Path $Target '.git')) -and $copied -gt 0 -and (-not $Upgrade)) {
  Write-Host 'Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree.'
  Write-Host 'CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so split the first commit so none is bigger: .claude/agents and .github, then .claude/skills, then .claude/hooks and .claude/settings.json, then everything else, and split a part again if it is over. Run git status first and check nothing private is staged.'
}
if (-not $Upgrade) { Write-Host 'Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet.' }
elseif ($upChanged) { Write-Host 'Done. Upgrade finished. Start Claude Code in a new session so it picks up the new agents and hooks.' }
else { Write-Host 'Done.' }
