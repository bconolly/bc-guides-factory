<#
Lightweight installer for the BC Guides harness (Windows PowerShell and PowerShell 7).
Usage: .\install.ps1 [-Target <folder>]     (default: current folder)
Copies template\ into the target without overwriting anything, looks at the
codebase, asks a few questions and records the answers in CLAUDE.md.
The answer parameters skip their prompts (used by the tests).
#>
[CmdletBinding()]
param(
  [string]$Target = '.',
  [string]$Name, [string]$Purpose, [string]$Stack,
  [string]$TestCommand, [string]$LintCommand, [string]$Deploy
)
$ErrorActionPreference = 'Stop'
$bound = $PSBoundParameters

$Src = Join-Path $PSScriptRoot 'template'
if (-not (Test-Path -LiteralPath $Target -PathType Container)) { throw "Target folder not found: $Target" }
$Target = (Resolve-Path -LiteralPath $Target).Path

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
  if ($rel -eq 'CLAUDE.md' -and (Test-Path -LiteralPath $dest)) {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $Target 'CLAUDE.harness.md')
    Write-Host '  kept your CLAUDE.md, saved template as CLAUDE.harness.md (merge it by hand)'
    $script:kept++; $script:harness = $true; return
  }
  if (Test-Path -LiteralPath $dest) { Write-Host "  kept existing $rel"; $script:kept++; return }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  Copy-Item -LiteralPath $_.FullName -Destination $dest
  $script:copied++
}
Write-Host "Copied $copied files, kept $kept existing."

# --- Questions (Enter accepts the default) ---
function Ask($key, $label, $default) {
  if ($bound.ContainsKey($key)) { $v = $bound[$key]; if ([string]::IsNullOrEmpty($v)) { return $default } else { return $v } }
  $a = Read-Host "$label [$default]"
  if ([string]::IsNullOrWhiteSpace($a)) { $default } else { $a }
}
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
$claude = Join-Path $Target 'CLAUDE.md'
if ($harness -or -not (Test-Path -LiteralPath $claude)) {
  Write-Host 'Your CLAUDE.md was kept, so add this to it by hand:'; Write-Host $block
} elseif (-not (Select-String -LiteralPath $claude -Pattern '^## Project$' -Quiet)) {
  Add-Content -LiteralPath $claude -Value $block
  Write-Host 'Recorded answers in CLAUDE.md.'
}
if ((Test-Path -LiteralPath (Join-Path $Target '.git')) -and $copied -gt 0) {
  Write-Host 'Commit the new harness files before you start Claude Code (git add, then git commit). Some setups refuse to dispatch agents over an uncommitted tree.'
  Write-Host 'CI checks each commit on a pull request is 400 changed lines or fewer (lock files and the vendored security-audit skill excluded), so make the first commit in three parts: .claude/agents and .claude/skills, then .claude/hooks and .claude/settings.json, then everything else. Run git status first and check nothing private is staged.'
}
Write-Host 'Done. Next: start Claude Code here and begin with the interview. Do not ask for code yet.'
