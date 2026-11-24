<#
Lightweight installer for the BC Guides harness (Windows PowerShell and PowerShell 7).
Usage: .\install.ps1 [-Target <folder>] [-Reconfigure]     (default: current folder)
Copies template\ into the target without overwriting anything, looks at the
codebase, asks a few questions and records the answers in CLAUDE.md.
If CLAUDE.md already has the installer's "## Project" section (the heading and its
"The commands above override" line, outside code fences) the project is set up: the
questions are skipped and the answers kept. -Reconfigure asks again and replaces only
the lines the installer wrote in that section.
The answer parameters skip their prompts (used by the tests).
#>
[CmdletBinding()]
param(
  [string]$Target = '.',
  [switch]$Reconfigure,
  [string]$Name, [string]$Purpose, [string]$Stack,
  [string]$TestCommand, [string]$LintCommand, [string]$Deploy
)
$ErrorActionPreference = 'Stop'
$bound = $PSBoundParameters

$Src = Join-Path $PSScriptRoot 'template'
if (-not (Test-Path -LiteralPath $Target -PathType Container)) { throw "Target folder not found: $Target" }
$Target = (Resolve-Path -LiteralPath $Target).Path
$claude = Join-Path $Target 'CLAUDE.md'
function Exists($p) { $null -ne (Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue) }
function IsLink($p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; ($null -ne $i) -and (($i.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) }
$ord = [StringComparison]::Ordinal
$setupDone = $false
# Set up means: the first "## Project" section outside a code fence holds the installer's marker line.
if ((Test-Path -LiteralPath $claude -PathType Leaf) -and -not (IsLink $claude)) {
  $f = $false; $seen = $false; $insec = $false; $m = $false
  foreach ($l in [IO.File]::ReadAllLines($claude)) {
    if ($l.StartsWith('```', $ord)) { $f = -not $f; continue }
    if ($f) { continue }
    if ($l.StartsWith('## ', $ord)) { $insec = (-not $seen) -and ($l -ceq '## Project'); if ($insec) { $seen = $true } }
    elseif ($insec -and $l.StartsWith('- The commands above override the default', $ord)) { $m = $true }
  }
  $setupDone = $seen -and $m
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
Write-Host "Looking at $Target"
Write-Host "  Detected stack: $stack"
Write-Host ("  Also found: " + $(if ($found) { $found -join ' ' } else { 'nothing else' }))

# --- Copy without overwriting ---
$copied = 0; $kept = 0; $harness = $false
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
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  Copy-Item -LiteralPath $_.FullName -Destination $dest
  $script:copied++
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
if ((Test-Path -LiteralPath (Join-Path $Target '.git')) -and $copied -gt 0) {
  Write-Host 'Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree.'
  Write-Host 'CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so make the first commit in three parts: .claude/agents and .claude/skills, then .claude/hooks and .claude/settings.json, then everything else. Run git status first and check nothing private is staged.'
}
Write-Host 'Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet.'
