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
each template file it wrote under .claude/, .github/scripts/, ci.yml and check.yml). It is committed with the other files.
-Upgrade brings a set-up project up to the current template (the same as install.sh --upgrade). Run it in your own terminal, not
inside Claude Code. Files under .claude/, .github/scripts/, ci.yml and check.yml: equal to the new template, unchanged; equal to the base,
so never edited, replaced after a copy to .harness-backup/<timestamp>/; edited by you (or not in the manifest) and the template
has moved since the base, kept, with the new version in <backup>/incoming/; removed by you, left out. Files new to the template
are added, other template files (docs/ and so on) only when missing, and files that are not in the template are never touched.
The stack comes from the "- Stack:" line in the Project section. On Windows the Rust-only files are never removed (kept, and named); elsewhere -RemoveAnswer answers the one removal question. Writes go through a temp file and a move.
The answer parameters skip their prompts (used by the tests).
#>
[CmdletBinding()]
param(
  [string]$Target = '.',
  [switch]$Reconfigure, [switch]$Upgrade, [switch]$Commit, [switch]$NoCommit,
  [string]$CommitAnswer, [string]$RemoveAnswer,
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
$CiRel = '.github/workflows/ci.yml'
$CheckRel = '.github/workflows/check.yml'
$onWindows = (-not (Test-Path variable:IsWindows)) -or $IsWindows
$RustOnlyRels = @('rust-toolchain.toml', 'deny.toml', $CiRel)
# The helper must not be called Git: PowerShell would call the function, not git.exe.
$gitExe = (Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
function Lit($paths) { @($paths | ForEach-Object { ":(literal)$_" }) }
# git writes progress to stderr, which would stop this script under -ErrorAction Stop in Windows PowerShell 5.1.
function Invoke-Git([string[]]$GitArgs) {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $o = & $gitExe -C $Target -c core.fsmonitor=false -c core.quotepath=off @GitArgs 2>&1; $script:gitExit = $LASTEXITCODE; $o } finally { $ErrorActionPreference = $old }
}
function Test-InWorkTree {
  if (-not $gitExe) { return $false }
  $rp = Invoke-Git @('rev-parse', '--is-inside-work-tree')
  ($script:gitExit -eq 0) -and ("$rp".Trim() -eq 'true')
}
function Get-PhysicalPath([string]$path) {
  if ($onWindows) { return $path }
  $todo = [System.Collections.Generic.List[string]]::new(); $todo.AddRange($path.Split('/')); $cur = ''; $hops = 0
  while ($todo.Count -gt 0) {
    $c = $todo[0]; $todo.RemoveAt(0)
    if (($c -eq '') -or ($c -eq '.')) { continue }
    if ($c -eq '..') { if ($cur) { $cur = $cur.Substring(0, $cur.LastIndexOf('/')) }; continue }
    $next = "$cur/$c"; $di = [IO.DirectoryInfo]::new($next); try { $lt = $di.LinkTarget } catch { return $null }
    if (-not $lt) { if (-not $di.Exists) { return $null }; $cur = $next; continue }
    if (++$hops -gt 40) { return $null }
    if ($lt.StartsWith('/', $ord)) { $cur = '' }
    $todo.InsertRange(0, [string[]]$lt.Split('/'))
  }
  if ($cur) { $cur } else { '/' }
}
function Set-GitRefusal([string]$why, [string]$fix) { $script:gitRefusal = "Could not read the git status of this project ($(StripCtlNl $why)). $fix, then run -Upgrade again. Nothing was changed."; $true }
function Test-GitRefused {
  if (Test-InWorkTree) { return $false }
  $p = Get-PhysicalPath $Target
  if (-not $p) { return (Set-GitRefusal "could not resolve the physical path of $Target" 'Fix the links or folder permissions on the way to it') }
  while ($true) {
    $g = Join-Path $p '.git'
    if ((Exists $g) -or (IsLink $g)) { return (Set-GitRefusal "it has a .git at $g but git cannot use it" 'Fix that or move .git away') }
    $up = Split-Path -Parent $p
    if ((-not $up) -or ($up -ceq $p)) { return $false }
    $p = $up
  }
}
# Sets $script:tcOut to the git status lines for the paths, minus untracked ones. False, with git's own message in tcOut, when git cannot answer.
function Get-TrackedChanges([string[]]$paths) {
  $st = @(Invoke-Git (@('status', '--porcelain', '--') + (Lit $paths)) | ForEach-Object { "$_" })
  if ($script:gitExit -ne 0) { $script:tcOut = $st; return $false }
  $script:tcOut = @($st | Where-Object { $_ -and -not $_.StartsWith('?? ', $ord) })
  $true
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
# Text that came from a file is printed without control characters (C0 and C1, so no escape sequences reach the terminal) and
# without bidi overrides (which can make text read backwards). Newlines stay.
function StripCtl([string]$s) { [regex]::Replace($s, '[\x00-\x09\x0B-\x1F\x7F-\x9F\u202A-\u202E\u2066-\u2069]', '') }
function StripCtlNl([string]$s) { (StripCtl $s).Replace("`n", '') }
# CLAUDE.md and the base are read byte for byte (Latin-1 maps every byte to one character), so the merge cannot change a character it does not touch.
$latin1 = [Text.Encoding]::GetEncoding(28591)
# Lines split on LF only (a CR stays on its line), as awk reads them. The result is wrapped in an array so an empty or one line
# file stays an array: assign it, never wrap the call in @().
function Split-Text([string]$t) {
  if ($t.Length -eq 0) { return , @() }
  $a = @($t -split "`n")
  if ($t.EndsWith("`n", $ord)) { $a = @($a[0..($a.Length - 2)]) }
  , $a
}
function Read-Lines([string]$p) { Split-Text ($latin1.GetString([IO.File]::ReadAllBytes($p))) }
# A line taken from CLAUDE.md as it is shown on screen: back to UTF-8, without control characters.
function Show([string]$t) { StripCtl ($utf8.GetString($latin1.GetBytes($t))) }
function IsPlain([string]$p) { (Test-Path -LiteralPath $p -PathType Leaf) -and -not (IsLink $p) }
function Test-Yes([string]$a) { $a.Trim() -match '^(y|yes)$' }
function ParentIsLink([string]$rel) {
  $par = $Target
  foreach ($sg in ((Split-Path -Parent $rel) -split '[\\/]')) { if (-not $sg) { continue }; $par = Join-Path $par $sg; if (IsLink $par) { return $true } }
  $false
}
function Test-PlainRel([string]$rel) { (IsPlain (Join-Path $Target $rel)) -and -not (ParentIsLink $rel) }
# Replace set: the template files under .claude/ and .github/scripts/, ci.yml and check.yml. Everything else is copied only if missing.
function Test-Prebase([string]$rel) {
  $pf = Join-Path $PSScriptRoot 'prebase-files.txt'
  if (-not (Test-Path -LiteralPath $pf -PathType Leaf)) { return $false }
  foreach ($ln in [IO.File]::ReadAllLines($pf)) { if ($ln.TrimEnd("`r") -ceq $rel) { return $true } }
  return $false
}
function InReplaceSet([string]$rel) {
  if ($rel.StartsWith("$baseRel/", $ord)) { return $false }
  $rel.StartsWith('.claude/', $ord) -or $rel.StartsWith('.github/scripts/', $ord) -or ($rel -ceq $CiRel) -or ($rel -ceq $CheckRel)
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
    if (Exists $dest) { [IO.File]::Replace($tmp, $dest, [NullString]::Value) } else { [IO.File]::Move($tmp, $dest) }
  } catch { $why = $_.Exception.Message; Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; $script:curTmp = ''; throw "Could not write $(RelTo $dest). $(StripCtl $why)" }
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
    if ((-not $h) -and (-not $basePresent) -and (-not (Exists $dest)) -and $leftOut.Contains($rel)) { $h = Get-Sha $from }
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
# The merge reads CLAUDE.md as bytes (one character per byte), which only suits UTF-8 or plain ASCII. A UTF-16 file (a BOM, or a
# NUL byte anywhere) would be merged into garbage, so -Upgrade refuses it before anything else is looked at.
if ($Upgrade -and (Test-Path -LiteralPath $claude -PathType Leaf)) {
  $cb = [IO.File]::ReadAllBytes($claude)
  $bom16 = ($cb.Length -ge 2) -and ((($cb[0] -eq 0xFF) -and ($cb[1] -eq 0xFE)) -or (($cb[0] -eq 0xFE) -and ($cb[1] -eq 0xFF)))
  if ($bom16 -or ([Array]::IndexOf($cb, [byte]0) -ge 0)) { throw 'CLAUDE.md is not UTF-8 (it looks like UTF-16). Save it as UTF-8 and run -Upgrade again. Nothing was changed.' }
}
function Get-ProjectSection([string]$path) {
  $sec = New-Object System.Collections.Generic.List[string]; $f = $false; $seen = $false; $insec = $false
  foreach ($l0 in (Read-Lines $path)) {
    $l = $l0.TrimEnd("`r")
    if ($l.StartsWith('```', $ord)) { $f = -not $f; continue }
    if ($f) { continue }
    if ($l.StartsWith('## ', $ord)) { $insec = (-not $seen) -and [string]::Equals($l, '## Project', $ord); if ($insec) { $seen = $true }; continue }
    if ($insec) { $sec.Add($l) }
  }
  if ($seen) { , $sec } else { $null }
}
# Set up means: the first "## Project" section outside a code fence holds the installer's marker line. Read the way the merge reads it.
if (Test-Path -LiteralPath $claude -PathType Leaf) {
  $sec = Get-ProjectSection $claude
  $setupDone = ($null -ne $sec) -and (@($sec | Where-Object { $_.StartsWith('- The commands above override the default', $ord) }).Count -gt 0)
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
function Test-RustStack([string]$s) { [regex]::IsMatch($s, '(?<![A-Za-z0-9_])rust(?![A-Za-z0-9_])', [Text.RegularExpressions.RegexOptions]::IgnoreCase) }
function Test-RustOnly([string]$rel) { $RustOnlyRels -ccontains $rel }
function Write-RustSkip([string]$rel) { Write-Host "  skipped $rel (Rust only)" }
function Get-RecordedStack {
  $sec = Get-ProjectSection $claude
  if ($null -eq $sec) { return '' }
  foreach ($l in $sec) { if ($l.StartsWith('- Stack:', $ord)) { return $l.Substring(8).Trim(' ', "`t") } }
  ''
}
function Test-KeepingAnswers { $setupDone -and -not $Reconfigure }
# An upgrade, or a plain re-run of a set-up project, trusts the "- Stack:" line the owner confirmed over file detection.
$stackSrc = ''; $stackRecorded = $false
function Resolve-Stack {
  if (-not ($Upgrade -or (Test-KeepingAnswers))) { return }
  $rec = Show (Get-RecordedStack)
  if (-not $rec) { return }
  $script:stack = $rec; if ([string]::Equals($script:stack.ToLowerInvariant(), 'rust', $ord)) { $script:stack = 'Rust' }
  $script:stackSrc = ' (from the Project section of CLAUDE.md)'; $script:stackRecorded = $true
}
Resolve-Stack
Write-Host "Looking at $Target"
if ($Upgrade -or $stackSrc) { Write-Host "  Stack: $stack$stackSrc" } else { Write-Host "  Detected stack: $stack" }
Write-Host ("  Also found: " + $(if ($found) { $found -join ' ' } else { 'nothing else' }))

# --- Upgrade: three-way merge of CLAUDE.md, line by line (the same as the awk program in install.sh) ---
# Never removes or edits an owner line, except one unchanged copy of a base line that the new template rewords (see Merge-GapFlush).
# A template line is added only when it is in the new template but not in the base (the template as of the last install) for that
# "## " section (outside code fences, not Project), and not already in the owner's section (trailing space and CR ignored). So
# lines the owner reworded or deleted stay as they are. An added line goes at the end of the owner's section, before trailing
# blanks. An indented line follows its parent: added with it when the parent is new, else right after the owner's copy of the
# parent (and its indented lines), else at the section end. A section the owner lacks (renamed or removed) is appended whole and
# noted. Line numbers are 1-based, as in awk. Keys that pair a section with a line are "section", a NUL, then the line.
$SEP = [string][char]0
$MG = @{}
function RTrim([string]$t) { $t.TrimEnd(' ', "`t", "`r") }
# -ceq is culture-sensitive (an ignorable character such as U+00AD compares equal to nothing), so lines are compared by ordinal value.
function Same([string]$a, [string]$b) { [string]::Equals($a, $b, $ord) }
function Add-ToList($dict, $key, [string]$v) {
  if (-not $dict.ContainsKey($key)) { $dict[$key] = New-Object System.Collections.Generic.List[string] }
  $dict[$key].Add($v)
}
function Merge-Init {
  $g = 'System.Collections.Generic.'
  $script:MG = @{
    bh = New-Object "${g}HashSet[string]"; bset = New-Object "${g}HashSet[string]"; BS = New-Object "${g}HashSet[string]"; TS = New-Object "${g}HashSet[string]"
    bl = New-Object "${g}Dictionary[string,${g}List[string]]"; th = New-Object "${g}List[string]"; tl = New-Object "${g}List[${g}List[string]]"
    anyT = New-Object "${g}Dictionary[string,string]"; first = New-Object "${g}Dictionary[string,int]"; sechead = New-Object "${g}Dictionary[int,string]"
    last = New-Object "${g}Dictionary[int,int]"; pres = New-Object "${g}HashSet[string]"; pidx = New-Object "${g}Dictionary[string,int]"
    exidx = New-Object "${g}Dictionary[string,int]"; ol = New-Object "${g}Dictionary[int,${g}List[string]]"; ni = New-Object "${g}Dictionary[int,${g}List[string]]"
    ad = New-Object "${g}Dictionary[int,${g}List[string]]"; repl = New-Object "${g}Dictionary[int,string]"; replIdx = New-Object "${g}HashSet[int]"
    mk = New-Object "${g}List[int]"; notes = New-Object "${g}List[string]"; added = New-Object "${g}List[string]"; n = 0; sec = 0
  }
}
# The reading pass: the base lines by section, the new template lines by section, and the owner's lines with their sections.
function Merge-Read([string[]]$baseLines, [string[]]$tmplLines, [string[]]$ownLines) {
  $bf = $false; $bcur = ''
  foreach ($raw in $baseLines) {
    $ln = RTrim $raw
    if ($ln.StartsWith('```', $ord)) { $bf = -not $bf }
    if ((-not $bf) -and $ln.StartsWith('## ', $ord)) { $bcur = $ln; [void]$MG.bh.Add($ln) }
    if ($bcur.Length -gt 0) {
      [void]$MG.bset.Add("$bcur$SEP$ln")
      if (($ln.Length -gt 0) -and (-not (Same $ln $bcur))) { Add-ToList $MG.bl $bcur $ln }
    }
  }
  $tf = $false; $cur = -1
  foreach ($raw in $tmplLines) {
    $ln = RTrim $raw
    if ($ln.StartsWith('```', $ord)) { $tf = -not $tf }
    if ((-not $tf) -and $ln.StartsWith('## ', $ord)) {
      if (Same $ln '## Project') { $cur = -1 }
      else { $MG.th.Add($ln); $MG.tl.Add((New-Object System.Collections.Generic.List[string])); $cur = $MG.th.Count - 1 }
    }
    if ($cur -ge 0) {
      $MG.tl[$cur].Add($ln)
      if (($ln.Length -gt 0) -and -not $MG.anyT.ContainsKey($ln)) { $MG.anyT[$ln] = $MG.th[$cur] }
    }
  }
  $MG.n = $ownLines.Count; $MG.raw = $ownLines
  $MG.so = New-Object 'int[]' ($ownLines.Count + 2); $MG.ind = New-Object 'bool[]' ($ownLines.Count + 2)
  $fence = $false
  for ($i = 1; $i -le $ownLines.Count; $i++) {
    $raw = $ownLines[$i - 1]; $ln = RTrim $raw; $quoted = $fence
    if ($ln.StartsWith('```', $ord)) { $fence = -not $fence; $quoted = $true }
    if ((-not $fence) -and $ln.StartsWith('## ', $ord)) {
      $MG.sec = $MG.sec + 1
      if (-not $MG.first.ContainsKey($ln)) { $MG.first[$ln] = $MG.sec }
      $MG.sechead[$MG.sec] = $ln
    }
    $MG.so[$i] = $MG.sec; $MG.ind[$i] = [regex]::IsMatch($raw, '^[ \t]+[^ \t\r]')
    if ($MG.sec -gt 0) {
      if ($ln.Length -gt 0) { $MG.last[$MG.sec] = $i; Add-ToList $MG.ol $MG.sec $ln }
      # Lines inside a code fence (and the fence lines) are quoted text, not rules: never recorded for adds or reword pairing.
      if (-not $quoted) {
        $key = "$($MG.sec)$SEP$ln"; [void]$MG.pres.Add($key)
        if (-not $MG.pidx.ContainsKey($key)) { $MG.pidx[$key] = $i }
        if (-not $MG.exidx.ContainsKey($key)) { $MG.exidx[$key] = $i }
      }
    }
  }
}
function Merge-Similar([string]$x, [string]$y) {
  $x = [regex]::Replace($x, '^[ \t]*(- |[0-9]+\. )?', ''); $y = [regex]::Replace($y, '^[ \t]*(- |[0-9]+\. )?', '')
  if (($x.Length -eq 0) -or ($y.Length -eq 0)) { return $false }
  if (Same ($x.Substring(0, [Math]::Min(10, $x.Length))) ($y.Substring(0, [Math]::Min(10, $y.Length)))) { return $true }
  Same ($x.Substring([Math]::Max(0, $x.Length - 10))) ($y.Substring([Math]::Max(0, $y.Length - 10)))
}
function Merge-DropNote([int]$s, [string]$old) {
  if ($MG.exidx.ContainsKey("$s$SEP$old")) { return $true }
  if ($MG.ol.ContainsKey($s)) {
    foreach ($c in $MG.ol[$s]) { if ((-not $MG.BS.Contains($c)) -and (-not $MG.TS.Contains($c)) -and (Merge-Similar $c $old)) { return $true } }
  }
  $false
}
# The heading of another section where the owner has the (trimmed) line, or ''.
function Merge-Elsewhere([int]$s, [string]$old) {
  for ($q = 1; $q -le $MG.sec; $q++) { if (($q -ne $s) -and $MG.pres.Contains("$q$SEP$old")) { return $MG.sechead[$q] } }
  ''
}
# One gap between two matched lines: the base lines the new template dropped and the new lines the owner lacks are paired one to
# one, but only when there are the same number of each. A paired base line that the owner still has (apart from trailing space
# and CR) is replaced in place by its new line. Any other dropped line stays and a note says so (naming the section when the
# owner moved it); one the template moved to another section is noted as moved.
function Merge-GapFlush([int]$s, $gapBase, $gapTmpl) {
  $dropped = New-Object System.Collections.Generic.List[string]; $fresh = New-Object System.Collections.Generic.List[string]
  foreach ($x in $gapBase) {
    if ($MG.TS.Contains($x)) { continue }
    if ($MG.anyT.ContainsKey($x)) { if ($MG.exidx.ContainsKey("$s$SEP$x")) { $MG.notes.Add("the template moved: $x to $($MG.anyT[$x]) (you still have it here)") } }
    else { $dropped.Add($x) }
  }
  foreach ($y in $gapTmpl) { if ($MG.BS.Contains($y) -or $MG.pres.Contains("$s$SEP$y")) { continue }; $fresh.Add($y) }
  for ($q = 0; $q -lt $dropped.Count; $q++) {
    $x = $dropped[$q]; $ex = 0
    if ($MG.exidx.ContainsKey("$s$SEP$x")) { $ex = $MG.exidx["$s$SEP$x"] }
    if (($dropped.Count -eq $fresh.Count) -and ($ex -gt 0) -and (-not $MG.repl.ContainsKey($ex))) {
      $new = $fresh[$q]; $MG.repl[$ex] = $new; [void]$MG.pres.Add("$s$SEP$new"); $MG.pidx["$s$SEP$new"] = $ex; [void]$MG.replIdx.Add($ex)
      $MG.notes.Add("reworded in the template, replaced your unchanged line: $x -> $new")
    } else {
      $eh = Merge-Elsewhere $s $x
      if (($eh.Length -gt 0) -and -not $MG.exidx.ContainsKey("$s$SEP$x")) { $MG.notes.Add("the template no longer has: $x (you still have it in $eh)") }
      elseif (Merge-DropNote $s $x) { $MG.notes.Add("the template no longer has: $x (you still have it)") }
    }
  }
}
# Lines up the base lines and the new template lines of one section (longest common run of equal lines) and flushes each gap.
function Merge-PairSection([int]$k, [string]$h, [int]$s) {
  $MG.BS.Clear(); $MG.TS.Clear()
  $bl = New-Object System.Collections.Generic.List[string]; $tl = New-Object System.Collections.Generic.List[string]
  if ($MG.bl.ContainsKey($h)) { foreach ($x in $MG.bl[$h]) { $bl.Add($x); [void]$MG.BS.Add($x) } }
  $sect = $MG.tl[$k]
  for ($j = 1; $j -lt $sect.Count; $j++) { if ($sect[$j].Length -gt 0) { $tl.Add($sect[$j]); [void]$MG.TS.Add($sect[$j]) } }
  $nb = $bl.Count; $nt = $tl.Count
  if (($nb -eq 0) -or ($nt -eq 0)) { return }
  $lcs = New-Object 'int[,]' ($nb + 2), ($nt + 2)
  for ($i = $nb - 1; $i -ge 0; $i--) {
    for ($j = $nt - 1; $j -ge 0; $j--) {
      if (Same ($bl[$i]) ($tl[$j])) { $lcs[$i, $j] = $lcs[($i + 1), ($j + 1)] + 1 }
      elseif ($lcs[($i + 1), $j] -gt $lcs[$i, ($j + 1)]) { $lcs[$i, $j] = $lcs[($i + 1), $j] }
      else { $lcs[$i, $j] = $lcs[$i, ($j + 1)] }
    }
  }
  $i = 0; $j = 0; $gb = New-Object System.Collections.Generic.List[string]; $gt = New-Object System.Collections.Generic.List[string]
  while (($i -lt $nb) -or ($j -lt $nt)) {
    if (($i -lt $nb) -and ($j -lt $nt) -and (Same ($bl[$i]) ($tl[$j]))) { Merge-GapFlush $s $gb $gt; $gb.Clear(); $gt.Clear(); $i++; $j++ }
    elseif (($j -ge $nt) -or (($i -lt $nb) -and ($lcs[($i + 1), $j] -ge $lcs[$i, ($j + 1)]))) { $gb.Add($bl[$i]); $i++ }
    else { $gt.Add($tl[$j]); $j++ }
  }
  Merge-GapFlush $s $gb $gt
}
# The end pass: for each template section, pair its lines, then queue each new line (after its parent, or at the section end).
function Merge-Adds {
  $done = New-Object 'System.Collections.Generic.HashSet[string]'; $queued = New-Object 'System.Collections.Generic.HashSet[string]'
  $isNew = New-Object 'System.Collections.Generic.HashSet[string]'; $missSeen = New-Object 'System.Collections.Generic.HashSet[string]'
  for ($k = 0; $k -lt $MG.th.Count; $k++) {
    $h = $MG.th[$k]
    if (-not $MG.first.ContainsKey($h)) { if ($missSeen.Add($h)) { $MG.mk.Add($k) }; continue }
    if (-not $done.Add($h)) { continue }
    $s = $MG.first[$h]; $sect = $MG.tl[$k]
    Merge-PairSection $k $h $s
    for ($j = 1; $j -lt $sect.Count; $j++) {
      $t = $sect[$j]
      if (($t.Length -eq 0) -or $MG.pres.Contains("$s$SEP$t") -or $MG.bset.Contains("$h$SEP$t") -or $queued.Contains("$s$SEP$t")) { continue }
      [void]$queued.Add("$s$SEP$t"); $MG.added.Add($t)
      $p = ''; $pq = $false
      if ($t -cmatch '^[ \t]') {
        for ($q = $j - 1; $q -ge 1; $q--) { if (($sect[$q].Length -gt 0) -and ($sect[$q] -cnotmatch '^[ \t]')) { $p = $sect[$q]; $pq = $isNew.Contains("$k,$q"); break } }
      }
      if (($p.Length -gt 0) -and (-not $pq) -and $MG.pidx.ContainsKey("$s$SEP$p")) {
        $e = $MG.pidx["$s$SEP$p"]
        while (($e + 1 -le $MG.n) -and ($MG.so[$e + 1] -eq $s) -and $MG.ind[$e + 1]) { $e++ }
        Add-ToList $MG.ni $e $t
      } else { [void]$isNew.Add("$k,$j"); Add-ToList $MG.ad $s $t }
    }
  }
}
# The merged file as a list of lines: the owner's lines with the replacements and additions, then the sections the owner lacks.
function Merge-Build([bool]$cr) {
  $eol = if ($cr) { "`r" } else { '' }
  $res = New-Object System.Collections.Generic.List[string]
  for ($i = 1; $i -le $MG.n; $i++) {
    if ($MG.repl.ContainsKey($i)) { $res.Add($MG.repl[$i] + $eol) } else { $res.Add($MG.raw[$i - 1]) }
    if ($MG.ni.ContainsKey($i)) { foreach ($x in $MG.ni[$i]) { $res.Add($x + $eol) } }
    $s = $MG.so[$i]
    if (($s -gt 0) -and ($i -eq $MG.last[$s]) -and $MG.ad.ContainsKey($s)) { foreach ($x in $MG.ad[$s]) { $res.Add($x + $eol) } }
  }
  if ($MG.n -gt 0) { $lastRaw = $MG.raw[$MG.n - 1]; if (($MG.mk.Count -gt 0) -and ((RTrim $lastRaw).Length -gt 0)) { $res.Add($eol) } }
  for ($m1 = 0; $m1 -lt $MG.mk.Count; $m1++) {
    $k = $MG.mk[$m1]; $sect = $MG.tl[$k]; $e = $sect.Count - 1
    while (($e -gt 0) -and ($sect[$e].Length -eq 0)) { $e-- }
    if ($m1 -gt 0) { $res.Add($eol) }
    if ($MG.bh.Contains($MG.th[$k])) { $MG.notes.Add("$($MG.th[$k]) was in the template at your last install or upgrade but is not in your CLAUDE.md (renamed or removed?). The template section was appended whole.") }
    for ($j = 0; $j -le $e; $j++) { $res.Add($sect[$j] + $eol); if ($sect[$j].Length -gt 0) { $MG.added.Add($sect[$j]) } }
  }
  , $res
}
# True when every line of $own (but the replaced ones, by 1-based number) is in $res in the same order. The check that a merge lost nothing.
function Test-OwnerKept($own, $res, $skip) {
  $want = New-Object System.Collections.Generic.List[string]
  for ($i = 0; $i -lt $own.Count; $i++) { if (-not $skip.Contains($i + 1)) { $want.Add($own[$i]) } }
  $at = 0
  foreach ($x in $res) { if (($at -lt $want.Count) -and (Same $x ($want[$at]))) { $at++ } }
  $at -eq $want.Count
}
$mergeRefused = 'The merged CLAUDE.md would have lost some of your lines, so CLAUDE.md was not changed. Nothing else was changed either.'
$claudeHash = ''; $claudeNew = $false; $mergedLines = $null
function Invoke-UpMerge {
  $bytes = [IO.File]::ReadAllBytes($claude); $script:claudeHash = Get-BytesSha $bytes
  $text = $latin1.GetString($bytes); $own = Split-Text $text
  Merge-Init
  Merge-Read (Read-Lines (Join-Path $Target "$baseRel/CLAUDE.md")) (Read-Lines (Join-Path $Src 'CLAUDE.md')) $own
  Merge-Adds
  $res = Merge-Build ($text.Contains("`r"))
  if (-not (Test-OwnerKept $own $res $MG.replIdx)) { throw $mergeRefused }
  $script:mergedLines = $res
  $same = ($own.Count -eq $res.Count)
  for ($i = 0; $same -and ($i -lt $own.Count); $i++) { if (-not (Same ($own[$i]) ($res[$i]))) { $same = $false } }
  $script:claudeNew = -not $same
}
# Through a temp file and a move (mode kept: the temp starts as a copy of CLAUDE.md), so a link swapped in for it is replaced, not written through.
function Write-UpClaude {
  if (IsLink $claude) { throw 'CLAUDE.md became a symbolic link, so it was not changed.' }
  $tmp = New-TmpName $claude; $script:curTmp = $tmp
  try { [IO.File]::Copy($claude, $tmp, $false) } catch { $script:curTmp = ''; throw 'Could not write CLAUDE.md.' }
  if ((IsLink $tmp) -or -not (Test-Path -LiteralPath $tmp -PathType Leaf)) { throw 'Could not write CLAUDE.md.' }
  # The merge was computed from the file as it was then. If it changed since, the merge is stale: refuse, keep the owner's file.
  if ((Get-Sha $claude) -cne $claudeHash) { throw 'CLAUDE.md changed while the upgrade ran, so it was not changed. Run -Upgrade again.' }
  if (-not (Test-OwnerKept (Read-Lines $claude) $mergedLines $MG.replIdx)) { throw $mergeRefused }
  # A read-only CLAUDE.md: the temp file is a copy, so it is read-only too and could not be written. Clear the flag on the temp
  # file and on the file it replaces (Replace refuses a read-only target), then put the owner's flag back.
  $attr = [IO.File]::GetAttributes($claude); $ro = ($attr -band [IO.FileAttributes]::ReadOnly) -ne 0
  if ($ro) { $rw = $attr -bxor [IO.FileAttributes]::ReadOnly; [IO.File]::SetAttributes($tmp, $rw); [IO.File]::SetAttributes($claude, $rw) }
  try {
    [IO.File]::WriteAllBytes($tmp, $latin1.GetBytes((($mergedLines -join "`n") + "`n")))
    Move-IntoPlace $tmp $claude
  } finally { if ($ro -and (Exists $claude)) { [IO.File]::SetAttributes($claude, $attr) } }
  $script:written += 'CLAUDE.md'
  foreach ($ln in $MG.added) { $t = Show $ln; if ($t.Length -gt 100) { $t = $t.Substring(0, 100) + '...' }; Write-Host "  added to CLAUDE.md: $t" }
}
# --- Upgrade: replace stale harness files, never touch the owner's own ---
$rep = New-Object System.Collections.Generic.List[string]; $add = New-Object System.Collections.Generic.List[string]
$rmYes = $false; $rmDone = New-Object System.Collections.Generic.List[string]; $rmOffer = New-Object System.Collections.Generic.List[string]
$keepEd = New-Object System.Collections.Generic.List[string]; $leftOut = New-Object System.Collections.Generic.List[string]
$upg = New-Object System.Collections.Generic.List[string]; $repDone = New-Object System.Collections.Generic.List[string]; $addDone = New-Object System.Collections.Generic.List[string]
$unchanged = 0; $backup = ''; $backupIgnored = $false; $basePresent = $false; $upChanged = $false; $denyExtra = @()
# True for a Rust project. A recorded Stack line decides alone; only without one do the base's ci.yml and a ci.yml that runs cargo count.
function Test-StackRust {
  if (Test-RustStack $stack) { return $true }
  if ($script:stackRecorded) { return $false }
  if ($basePresent -and (Get-MfHash $CiRel)) { return $true }
  $ci = Join-Path $Target $CiRel
  [bool]((IsPlain $ci) -and (Select-String -LiteralPath $ci -Pattern 'cargo' -SimpleMatch -CaseSensitive -Quiet))
}
function Get-RustOnlyClass([string]$rel) {
  $f = Join-Path $Target $rel
  if ((IsLink $f) -or (ParentIsLink $rel)) { return 'link' }
  if (-not (Exists $f)) { return 'missing' }
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return 'changed' }
  $h = Get-Sha $f
  if ($h -ceq (Get-Sha (Join-Path $Src $rel))) { return 'unchanged' }
  $bh = if ($basePresent) { Get-MfHash $rel } else { '' }
  if ($bh -and ($h -ceq $bh)) { 'unchanged' } else { 'changed' }
}
function Test-RustUncommitted([string]$rel) {
  if (-not (Test-InWorkTree)) { return (Test-GitRefused) }
  if (-not (Get-TrackedChanges @($rel))) { return $true }
  $script:tcOut.Count -gt 0
}
function Get-RustKeepReason([string]$rel) {
  switch (Get-RustOnlyClass $rel) {
    'missing' { return $null }
    'changed' { return 'but you changed it' }
    'link' { return 'but it is a symbolic link' }
  }
  if (Test-RustUncommitted $rel) { 'uncommitted changes' } else { '' }
}
function Read-Answer([string]$param, [string]$q, [switch]$Echo) {
  $given = $bound.ContainsKey($param)
  if ((-not $given) -and (-not [Console]::IsInputRedirected)) { try { return (Read-Host $q) } catch { return $null } }
  if ($Echo) { Write-Host "${q}: " }
  if ($given) { $bound[$param] } else { $null }
}
function Write-RustKept([string]$rel, [string]$why, [string]$lead = 'Rust only, ') { Write-Host "  kept $rel ($lead$why)" }
function Invoke-UpRustOnly([string]$rel) {
  if (-not $script:stackRecorded) { Write-RustSkip $rel; return }
  $why = Get-RustKeepReason $rel
  if ($null -eq $why) { Write-RustSkip $rel; return }
  if ($why) { Write-RustKept $rel $why; return }
  if ($onWindows) { Write-RustKept $rel 'not removed on Windows'; return }
  $script:rmOffer.Add($rel); Write-RustSkip $rel
}
function Invoke-UpOffer {
  $script:rmYes = $false
  if ($rmOffer.Count -eq 0) { return }
  foreach ($rel in $rmOffer) { Write-Host "  $rel" }
  if ($rmOffer.Contains($CiRel)) { Write-Host 'ci.yml holds the CI checks.' }
  $q = "Remove these $($rmOffer.Count) Rust-only files? They are unchanged from the template and this is not a Rust project (Stack: $(StripCtl $stack)). Copies go to the backup. [y/N]"
  $ans = Read-Answer 'RemoveAnswer' $q -Echo
  if ($null -ne $ans -and (Test-Yes $ans)) { $script:rmYes = $true; return }
  foreach ($rel in $rmOffer) { Write-RustKept $rel 'you answered no' '' }
}
$PinScript = 't="$(cd -P -- "$1" 2>/dev/null && pwd -P)" || exit 3
[ "$2" = . ] || t="$t/$2"
cd -P -- "$t" 2>/dev/null && [ "$(pwd -P)" = "$t" ] || exit 3
[ -f "$3" ] && [ ! -L "$3" ] && cmp -s "$3" "$4" || exit 3
rm -f -- "$3"'
function Invoke-PinnedSh([string]$rel, [string]$bkf) {
  $dir = Split-Path -Parent $rel; if (-not $dir) { $dir = '.' }
  & /bin/sh -c $PinScript sh ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Target)) $dir (Split-Path -Leaf $rel) $bkf
  $LASTEXITCODE
}
function Remove-Pinned([string]$rel) {
  $bkf = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath((Join-Path $backup $rel))
  try { $rc = Invoke-PinnedSh $rel $bkf } catch { $rc = 1 }
  if ($rc -eq 0) { return $true }
  if ($rc -eq 3) { return $false }
  Write-Host "Could not remove $rel."
  throw "Could not remove $rel."
}
function Remove-UpRustOnly {
  if (-not $script:rmYes) { return }
  foreach ($rel in $rmOffer) {
    $why = Get-RustKeepReason $rel
    if ($null -eq $why) { continue }
    if ($why) { Write-RustKept $rel $why; continue }
    if (Remove-Pinned $rel) { $rmDone.Add($rel) } else { Write-RustKept $rel 'no matching backup copy' }
  }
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
    if ((-not $rust) -and (Test-RustOnly $rel)) { Invoke-UpRustOnly $rel; continue }
    if ($rel -ceq 'CLAUDE.md') { continue }
    if (ParentIsLink $rel) { Write-Host "  skipped $rel (a parent folder is a symbolic link)"; $script:unchanged++; continue }
    if (IsLink $dest) { Write-Host "  skipped $rel (is a symbolic link)"; $script:unchanged++; continue }
    $bad = Get-ParentFile $rel
    if ($bad) { throw "$bad is a file, not a folder, so $rel cannot be written there. Nothing was changed." }
    if (-not (Exists $dest)) {
      # In the manifest but gone: the owner removed it on purpose. Not in the manifest: new to the template.
      if ((InReplaceSet $rel) -and ((Get-MfHash $rel) -or ((-not $basePresent) -and (Test-Prebase $rel)))) { $leftOut.Add($rel) } else { $add.Add($rel) }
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
  if (-not (Test-InWorkTree)) { return $false }
  $ex = ("$(Invoke-Git @('rev-parse', '--git-path', 'info/exclude'))").Trim()
  if (($script:gitExit -ne 0) -or (-not $ex)) { return $false }
  if (-not [IO.Path]::IsPathRooted($ex)) { $ex = Join-Path $Target $ex }
  if (IsLink $ex) { Write-Host "  $ex is a symbolic link, so $pat was not added to it."; return $false }
  $cur = ''
  if (Test-Path -LiteralPath $ex -PathType Leaf) { $cur = [IO.File]::ReadAllText($ex); if (($cur -split "`r?`n") -ccontains $pat) { return $true } }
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
  if (-not (Test-PlainRel $rel)) { throw $gone }
  $to = Join-Path $script:backup $rel
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
  [IO.File]::Copy($from, $to, $false)
  if ((IsLink $from) -or (IsLink $to) -or -not (Test-Path -LiteralPath $to -PathType Leaf)) { Remove-Item -LiteralPath $to -Force -ErrorAction SilentlyContinue; throw $gone }
}
# Copies each file that will change to .harness-backup/<timestamp>/<path>, and the incoming template version of each file the owner
# edited (kept) to <backup>/incoming/<path>.
function New-UpBackup {
  $script:backup = ''
  $nb = if ($basePresent) { 0 } else { $leftOut.Count }
  if (($upg.Count -eq 0) -and ($keepEd.Count -eq 0) -and ($nb -eq 0) -and -not $script:rmYes) { return }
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
  if ($script:rmYes) { foreach ($rel in $rmOffer) { if (Test-PlainRel $rel) { Copy-ToBackup $rel } } }
  foreach ($rel in $keepEd) {
    $to = Join-Path $bk "incoming/$rel"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
    [IO.File]::Copy((Join-Path $Src $rel), $to, $false)
  }
  if ($nb -gt 0) {
    foreach ($rel in $leftOut) {
      $to = Join-Path $bk "incoming/$rel"
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
      [IO.File]::Copy((Join-Path $Src $rel), $to, $false)
    }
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
# In a git repo, refuses while a file the upgrade would replace or merge has uncommitted changes (CLAUDE.md only when it will change),
# or the recorded base is not committed as it is. Untracked files do not block: they are backed up. If git itself cannot answer, it refuses.
function Test-UpDirty {
  if (-not (Test-InWorkTree)) {
    if (Test-GitRefused) { throw $script:gitRefusal }
    return
  }
  # The commit step leaves staged changes alone and does not commit then, so refuse now, before any file is written.
  if (-not $NoCommit) {
    Invoke-Git @('diff', '--cached', '--quiet') | Out-Null
    if ($script:gitExit -ne 0) { throw 'Did not upgrade: you have staged changes, and the installer leaves them alone. Commit or unstage them first (or use -NoCommit). Nothing was changed.' }
  }
  # Only a committed base is trusted: one that is modified, staged or not in git at all could have been planted.
  if ($basePresent) {
    $st = @(Invoke-Git (@('status', '--porcelain', '--') + (Lit @($baseRel))) | ForEach-Object { "$_" })
    if ($script:gitExit -ne 0) { throw "Could not read the git status. Nothing was changed. Git said: $(StripCtl ($st -join ' '))" }
    Invoke-Git (@('ls-files', '--error-unmatch', '--') + (Lit @($baseRel))) | Out-Null
    $untracked = $script:gitExit -ne 0
    # An untracked base that git ignores is trusted: an ignored file cannot arrive by a pull or a pull request.
    $trusted = $false
    if ($untracked -and ($st.Count -eq 0)) {
      $lf = @(Invoke-Git (@('ls-files', '--') + (Lit @($baseRel))))
      if (($script:gitExit -eq 0) -and ($lf.Count -eq 0)) { Invoke-Git @('check-ignore', '-q', '--', "$baseRel/CLAUDE.md") | Out-Null; $trusted = ($script:gitExit -eq 0); if ($trusted) { Invoke-Git @('check-ignore', '-q', '--', "$baseRel/manifest.sha256") | Out-Null; $trusted = ($script:gitExit -eq 0) } }
    }
    if (-not $trusted -and (($st.Count -gt 0) -or $untracked)) { throw "Did not upgrade: the recorded base in $baseRel/ is not committed, or differs from the last commit, so it cannot be trusted. Commit it (or restore it with git checkout) and run -Upgrade again. Nothing was changed." }
  }
  $paths = @($rep); if ($claudeNew) { $paths += 'CLAUDE.md' }
  if ($paths.Count -eq 0) { return }   # no paths would mean the whole tree
  if (-not (Get-TrackedChanges $paths)) { throw "Could not read the git status. Nothing was changed. Git said: $(StripCtl ($script:tcOut -join ' '))" }
  $dirty = $script:tcOut
  if ($dirty.Count -gt 0) { throw ("These files have uncommitted changes and the upgrade would change them. Commit or stash them first, then run -Upgrade again. Nothing was changed:`n" + ((@($dirty | ForEach-Object { StripCtl $_ })) -join "`n")) }
}
# Without a base the owner's CLAUDE.md cannot be compared with anything, so it is not changed. The template is saved beside it.
function Write-UpNoBase {
  Write-Host 'CLAUDE.md has no recorded base, so it was not changed. Compare it with CLAUDE.harness.md by hand (diff CLAUDE.md CLAUDE.harness.md).'
  $made = $false; $hm = Join-Path $Target 'CLAUDE.harness.md'
  # CreateNew follows a link (even a dangling one), so a link or anything else already there is left alone.
  if ((-not (Exists $hm)) -and (-not (IsLink $hm))) {
    try {
      $fs = [IO.File]::Open($hm, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
      try { $tb = [IO.File]::ReadAllBytes((Join-Path $Src 'CLAUDE.md')); $fs.Write($tb, 0, $tb.Length) } finally { $fs.Dispose() }
      $made = $true
    } catch { }
  }
  if ($made) {
    Write-Host '  wrote CLAUDE.harness.md (the new template). Delete it when you have merged what you want. It is not committed.'
    $pre = ''
    if ($gitExe) { $po = Invoke-Git @('rev-parse', '--show-prefix'); if ($script:gitExit -eq 0) { $pre = "$po".Trim() } }
    [void](Add-GitExclude "/${pre}CLAUDE.harness.md")
  } else { Write-Host '  CLAUDE.harness.md already exists, so it was left as it is.' }
  Write-Host 'The base is now recorded from the new template. Template lines you do not merge by hand from CLAUDE.harness.md will count as removed by you on the next upgrade.'
}
# The entries of the "deny" list in a settings file, without control characters. Read as JSON when it parses, else at text level
# (not a JSON parser: it reads from "deny" to the next "]" and takes the quoted strings).
function Get-DenyEntries([string]$p) {
  $out = @()
  try {
    $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json
    foreach ($e in @($j.permissions.deny)) { if ($e -is [string]) { $out += $e } }
  } catch {
    $out = @(); $tx = [IO.File]::ReadAllText($p); $mm = [regex]::Match($tx, '"deny"\s*:')
    if ($mm.Success) {
      $body = $tx.Substring($mm.Index + $mm.Length); $end = $body.IndexOf(']')
      if ($end -ge 0) { $body = $body.Substring(0, $end) }
      foreach ($qm in [regex]::Matches($body, '"((?:[^"\\]|\\.)*)"')) { $out += $qm.Groups[1].Value }
    }
  }
  @($out | ForEach-Object { StripCtl $_ })
}
# Run before anything is written: the owner's deny rules that the new template does not have, when settings.json is replaced or kept.
function Get-UpDeny {
  $rel = '.claude/settings.json'
  if (-not ($rep.Contains($rel) -or $keepEd.Contains($rel))) { return }
  $mine = @(Get-DenyEntries (Join-Path $Target $rel)); $tm = @(Get-DenyEntries (Join-Path $Src $rel))
  $script:denyExtra = @($mine | Where-Object { $tm -cnotcontains $_ })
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
  foreach ($rel in $leftOut) {
    if ($basePresent) { Write-Host "  left out $rel (you removed it)" }
    else { Write-Host "  not added $rel (missing, and with no recorded base the installer cannot tell a removal from a file new to the template). The template's copy is in $backup/incoming/$rel if you want it." }
  }
  if ($claudeNew) { Write-UpClaude }
  if ($basePresent) { foreach ($nt in $MG.notes) { Write-Host "  note: $(Show $nt)" } }
}
function Write-UpReport {
  if ($claudeNew) { Write-Host 'CLAUDE.md: your own lines are kept. New template lines were added, and an unchanged line the template reworded was replaced in place.' }
  $sum = "Upgrade: $($repDone.Count) replaced, $($addDone.Count) added"
  if ($keepEd.Count -gt 0) { $sum += ", $($keepEd.Count) kept (differ from the recorded base)" }
  if ($leftOut.Count -gt 0) { if ($basePresent) { $sum += ", $($leftOut.Count) left out (you removed them)" } else { $sum += ", $($leftOut.Count) not added (missing)" } }
  if ($rmDone.Count -gt 0) { $sum += ", $($rmDone.Count) removed (Rust only, unchanged)" }
  Write-Host "$sum, $unchanged unchanged."
  if ($rmDone.Count -gt 0) {
    Write-Host 'Rust-only files removed, because they were unchanged from the template and you answered yes:'
    foreach ($rel in $rmDone) { Write-Host "  removed $rel (copy in $backup/$rel)" }
  }
  if ($repDone.Count -gt 0) {
    if ($basePresent) { Write-Host "Files replaced because you had not changed them since the last install or upgrade. The old copies are in ${backup}:" }
    else { Write-Host "Files replaced because they differed from the new template (no base was recorded, so your edits cannot be told apart). If you edited any of these on purpose, your copy is in ${backup}:" }
    foreach ($rel in $repDone) { Write-Host "  $rel" }
  }
  if ($denyExtra.Count -gt 0) {
    Write-Host 'Warning: .claude/settings.json has deny rules that the new template does not have (a replaced file loses them, a kept file keeps them):'
    foreach ($dn in $denyExtra) { Write-Host "    $dn" }
    if ($denyExtra -ccontains 'Edit(/docs/plan/APPROVED)') {
      if ($keepEd.Contains('.claude/settings.json')) { Write-Host "  Your kept settings.json still denies Edit(/docs/plan/APPROVED). Move it to permissions.ask, as in $backup/incoming/.claude/settings.json." }
      else { Write-Host '  Edit(/docs/plan/APPROVED) moved from deny to ask on purpose, so do not add it back to deny.' }
    }
    Write-Host "  Your copy is in $backup/.claude/settings.json if it was replaced. If it was kept, the new version is in $backup/incoming/.claude/settings.json. Check the rules still say what you want."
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
  if ($basePresent) { Invoke-UpMerge }
  Test-UpDirty
  Get-UpDeny
  Invoke-UpOffer
  foreach ($rel in $rep) { $upg.Add($rel) }   # paths the upgrade changed in files git may track
  if ($claudeNew) { $upg.Add('CLAUDE.md') }
  New-UpBackup
  try { Remove-UpRustOnly; Invoke-UpApply; if (-not $basePresent) { Write-UpNoBase }; Write-Base }
  catch {
    # On any failure while files are being written: remove the temp file in flight and say where the old files are.
    if ($script:curTmp) { Remove-Item -LiteralPath $script:curTmp -Force -ErrorAction SilentlyContinue }
    $where = if ($backup) { $backup } else { '(no backup was made yet)' }
    Write-Host "Upgrade stopped part way. Your old files are in $where. Restore from there."
    throw
  }
  if (($written.Count -gt 0) -or ($keepEd.Count -gt 0) -or ($rmDone.Count -gt 0)) { $script:upChanged = $true; Write-UpReport }
  else {
    Write-Host "Upgrade: 0 replaced, 0 added, $unchanged unchanged."
    if ($leftOut.Count -gt 0) { if ($basePresent) { Write-Host "  $($leftOut.Count) left out (you removed them):" } else { Write-Host "  $($leftOut.Count) not added (missing, and there is no recorded base to say whether you removed them):" }; foreach ($rel in $leftOut) { Write-Host "    $rel" } }
    Write-Host 'Already up to date.'
  }
}

# --- Questions (Enter accepts the default) ---
function Ask($key, $label, $default) {
  if ($bound.ContainsKey($key)) { $v = $bound[$key]; if ([string]::IsNullOrEmpty($v)) { $v = $default } }
  else { $v = Read-Host "$label [$default]"; if ([string]::IsNullOrWhiteSpace($v)) { $v = $default } }
  StripCtlNl $v
}
function Read-Answers {
  Write-Host ''; Write-Host 'A few questions to fill in CLAUDE.md (Enter accepts the default).'
  $script:name    = Ask 'Name' 'Project name' (Split-Path -Leaf $Target)
  $script:purpose = Ask 'Purpose' 'One line: what does it do and for whom' 'to be filled in'
  $script:stack   = Ask 'Stack' 'Stack' $script:stack
  $script:testCmd = Ask 'TestCommand' 'Test command' $script:testCmd
  $script:lintCmd = Ask 'LintCommand' 'Lint command' $script:lintCmd
  $script:deploy  = Ask 'Deploy' 'Where does it deploy' 'not decided'
}
# --- Copy without overwriting ---
$copied = 0; $kept = 0; $harness = $false; $written = @()
if ($Upgrade) { Invoke-Upgrade } else {
if (-not (Test-KeepingAnswers)) { Read-Answers }
$rustStack = Test-RustStack $stack
Get-ChildItem -LiteralPath $Src -Recurse -File -Force | ForEach-Object {
  $rel = $_.FullName.Substring($Src.Length).TrimStart('\', '/') -replace '\\', '/'
  if ((-not $rustStack) -and (Test-RustOnly $rel)) {
    Write-RustSkip $rel; return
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

if (Test-KeepingAnswers) {
  Write-Host ''; Write-Host 'Already set up (CLAUDE.md has a Project section). Keeping your answers. Run with -Reconfigure to answer the questions again.'
} else {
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
# 400 line limit needs. Files are grouped (agents and .github, skills a to p, the other skills, hooks and settings, the rest) and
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
$secretRe = ''
try {
  $secretLines = @(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'scripts/secret-patterns.txt') -ErrorAction Stop | Where-Object { $_ -and -not $_.StartsWith('#') })
  if ($secretLines.Count -gt 0) { $secretRe = $secretLines -join '|'; [void][regex]::new($secretRe) }
} catch { $secretRe = '' }
# The first of the files that looks like it holds a secret, or ''. The patterns are scripts/secret-patterns.txt, shared with the engine and install.sh; if it cannot be read nothing is committed.
function Find-Secret($list) {
  if (-not $secretRe) { return '' }
  foreach ($p in $list) { if (-not (Test-Path -LiteralPath (Join-Path $Target $p))) { continue }; if (Select-String -LiteralPath (Join-Path $Target $p) -Pattern $secretRe -CaseSensitive -Quiet) { return $p } }
  ''
}
# An upgrade's own paths may already be tracked: the base record and each file it replaced or merged.
function Test-Upgraded([string]$p) { ($Upgrade -and $p.StartsWith("$baseRel/", $ord)) -or $upg.Contains($p) }
$msgHead = 'Add BC Guides harness'; $noun = 'new'
if ($Upgrade) { $msgHead = 'Upgrade BC Guides harness'; $noun = 'changed' }
$lockRe = '(^|/)(Cargo\.lock|package-lock\.json|yarn\.lock|pnpm-lock\.yaml|npm-shrinkwrap\.json|bun\.lock|bun\.lockb|fsm-history\.jsonl)$'
function Test-InHead([string]$p) { Invoke-Git @('cat-file', '-e', "HEAD:./$p") | Out-Null; $script:gitExit -eq 0 }
function Get-Weight([string]$p) {
  # CI excludes the skill by its path from the repo top, so only when the target is the repo root.
  if ((-not $prefix) -and $p -like '.claude/skills/security-audit/*') { return 0 }
  if ($p -cmatch $lockRe) { return 0 }
  # A file already in HEAD (an upgrade changed it) counts its added and deleted lines, as CI does. Binary files print "-" and count 0.
  if (Test-InHead $p) {
    $tot = 0
    foreach ($ln in @(Invoke-Git (@('diff', '--numstat', 'HEAD', '--') + (Lit @($p))))) {
      $nm = [regex]::Match("$ln", '^(\d+|-)\t(\d+|-)\t')
      if ($nm.Success) { foreach ($gi in 1, 2) { if ($nm.Groups[$gi].Value -ne '-') { $tot += [int]$nm.Groups[$gi].Value } } }
    }
    return $tot
  }
  $full = Join-Path $Target $p
  # Like git: binary means a NUL byte in the first 8000 bytes.
  $fs = [IO.File]::OpenRead($full)
  try { $buf = New-Object byte[] 8000; $got = $fs.Read($buf, 0, 8000) } finally { $fs.Dispose() }
  if ($got -gt 0 -and [Array]::IndexOf($buf, [byte]0, 0, $got) -ge 0) { return 0 }
  @([IO.File]::ReadAllLines($full)).Count
}
function Get-Group([string]$p) {
  if ($p -clike '.claude/agents/*' -or $p -clike '.github/*') { 1 }
  elseif ($p -clike '.claude/skills/[abcdefghijklmnop]*') { 2 }
  elseif ($p -clike '.claude/skills/*') { 3 }
  elseif ($p -clike '.claude/hooks/*' -or $p -ceq '.claude/settings.json') { 4 }
  else { 5 }
}
$committed = $false; $commitMsg = ''; $inGit = $false; $anyCommit = 0
function Test-Removed([string]$p) { $rmDone.Contains($p) }
function Test-Tracked([string]$p) { Invoke-Git (@('ls-files', '--error-unmatch', '--') + (Lit @($p))) | Out-Null; $script:gitExit -eq 0 }
if ((-not $NoCommit) -and (($written.Count + $rmDone.Count) -gt 0)) { $inGit = Test-InWorkTree }
if ($inGit) {
  $files = @()
  foreach ($p in (@($written) + @($rmDone))) {
    if (Test-Removed $p) { if (Test-Tracked $p) { $files += $p }; continue }
    # check-ignore does not accept pathspec magic. The paths are the installer's own plain names.
    Invoke-Git @('check-ignore', '-q', '--', $p) | Out-Null; $ignored = ($script:gitExit -eq 0)
    if ($ignored) { Write-Host "  not committing $p (your .gitignore ignores it)"; continue }
    if ((Test-Tracked $p) -and -not (Test-Upgraded $p)) { Write-Host "  not committing $p (git already tracks that path)"; continue }
    $files += $p
  }
  $hit = Find-Secret $files
  if ($files.Count -eq 0) { }
  elseif (-not $secretRe) { $commitMsg = 'Did not commit: the secret patterns (scripts/secret-patterns.txt) cannot be read, so the files could not be checked. Check them, then commit by hand.' }
  elseif ($hit) { $commitMsg = "Did not commit: $hit looks like it holds a secret. Check it, then commit by hand." }
  else {
    Invoke-Git @('diff', '--cached', '--quiet') | Out-Null
    if ($script:gitExit -ne 0) { $commitMsg = 'Did not commit: you have staged changes, and the installer leaves them alone. Commit or unstage them first.' }
    else {
      $go = $false
      if ($Commit) { $go = $true }
      else {
        $top = ("$(Invoke-Git @('rev-parse', '--show-toplevel'))").Trim()
        $ans = Read-Answer 'CommitAnswer' "Commit these $($files.Count) $noun files now, to the repo at $top (only these, nothing else)? [Y/n]"
        # No answer at all (input closed or redirected) means no.
        if ($null -ne $ans -and (($ans -eq '') -or (Test-Yes $ans))) { $go = $true }
      }
      # A file may have been edited while the prompt waited: scan again before anything is added.
      if ($go) { $hit = Find-Secret $files; if ($hit) { $go = $false; $commitMsg = "Did not commit: $hit looks like it holds a secret. Check it, then commit by hand." } }
      if ($go) {
        $ok = $true; $made = 0; $doneFiles = @(); $extra = ''; $err = ''; $prefix = ("$(Invoke-Git @('rev-parse', '--show-prefix'))").Trim()
        # Ordinal sort inside each group, so the split is the same on every system (the bash installer uses LC_ALL=C sort).
        $sorted = @($files); [Array]::Sort($sorted, [StringComparer]::Ordinal)
        $ordered = @(1..5 | ForEach-Object { $g = $_; $sorted | Where-Object { (Get-Group $_) -eq $g } })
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
          if ($rc -eq 0) { $o2 = Invoke-Git (@('commit', '-q', '-m', "$msgHead (part $part of $nparts)", '--') + (Lit $sel)); $rc = $script:gitExit }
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
          if ($err) { $commitMsg += " Git said: $(StripCtl $err)" }
          $commitMsg += ' Commit the rest by hand.'
        } else {
          # A hook or another tool can undo a commit after it was made. Check before saying it worked.
          $gone = $false
          foreach ($p in $files) { if ((Test-InHead $p) -eq (Test-Removed $p)) { $gone = $true } }
          if ($gone) {
            Invoke-Git (@('reset', '-q', '--') + (Lit $files)) | Out-Null
            $where = 'The files are still in your folder and are not staged.'
            if (@($files | Where-Object { Test-Removed $_ }).Count -gt 0) { $where = "The written files are still in your folder and are not staged. The removed files are only in the backup, $backup." }
            $commitMsg = "The commit was made but is no longer there: something undid it (a hook or another tool). $where Nothing was bypassed. Commit them by hand, or follow your project's review rules for these paths."
          } elseif ($extra) { $commitMsg = "A hook changed which files the commits hold (commits$extra, of $made made). Review HEAD before you push." }
          else { $committed = $true; Write-Host "Committed $($files.Count) $noun files in $made commit(s). Git hooks ran as normal. Your other changes were not touched." }
        }
      }
    }
  }
  if ($commitMsg) { Write-Host $commitMsg }
}
if ((-not $committed) -and ($anyCommit -eq 0) -and (Test-Path -LiteralPath (Join-Path $Target '.git')) -and $copied -gt 0 -and (-not $Upgrade)) {
  Write-Host 'Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree.'
  Write-Host 'CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so pack the first commits by line count, not by a fixed number of parts. Add one folder at a time in this order: .claude/agents, .github, each folder in .claude/skills, .claude/hooks, .claude/settings.json, then each remaining top-level folder or file, one at a time. After each git add, count with git diff --cached --numstat (lock files and the vendored security-audit skill do not count), and commit before adding a folder that would take the total over 400. If one folder is over 400 on its own, add it by file. Run git status first and check nothing private is staged.'
}
if ([System.Environment]::OSVersion.Platform -eq 'Win32NT' -and -not $Upgrade) { Write-Host 'Note: Claude Code''s Bash sandbox is on in .claude/settings.json. It runs on macOS, Linux and WSL2, not on native Windows, where Claude Code refuses to start in this project. On Windows, run Claude Code inside a WSL2 distribution.' }
if ((Test-PlainRel '.github/CODEOWNERS') -and (Select-String -LiteralPath (Join-Path $Target '.github/CODEOWNERS') -Pattern '^[^#]*@your-github-handle' -CaseSensitive -Quiet)) {
  Write-Host 'Reminder: .github/CODEOWNERS still holds the placeholder @your-github-handle, so those lines name nobody. Replace it with your own GitHub handle or a team.'
}
if (-not $Upgrade) { Write-Host 'Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet.' }
elseif ($upChanged) { Write-Host 'Done. Upgrade finished. Start Claude Code in a new session so it picks up the new agents and hooks.' }
else { Write-Host 'Done.' }
