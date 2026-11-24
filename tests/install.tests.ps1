# Tests for install.ps1. Run: pwsh -File tests/install.tests.ps1
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check($name, [bool]$ok) { if ($ok) { $script:pass++; "ok   $name" } else { $script:fail++; "FAIL $name" } }
function NewDir { $d = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid()); New-Item -ItemType Directory $d | Out-Null; $d }
function Install($d, $extra = @{}) {
  $a = @{ Target = $d; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = '' }
  foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }
  & (Join-Path $Root 'install.ps1') @a | Out-Null
}

# 1. Empty dir: copies template, defaults to Rust, writes answers
$d = NewDir; Install $d
Check 'copies agents' (Test-Path "$d/.claude/agents/developer.md")
Check 'copies security skill' (Test-Path "$d/.claude/skills/security-audit/SKILL.md")
$sec = "$d/docs/plan/security.md"
$secText = if (Test-Path $sec) { Get-Content $sec -Raw } else { '' }
Check 'copies STRIDE and security questions' (($secText -match '(?m)^## Authentication') -and ($secText -match '(?m)^## Authorisation') -and ($secText -match '(?m)^## Roles'))
Check 'copies plan gate hook and settings' ((Test-Path "$d/.claude/hooks/plan-gate.sh") -and (Test-Path "$d/.claude/settings.json"))
Check 'copies plan template' (Test-Path "$d/docs/plan/plan.md")
Check 'copies evals' (Test-Path "$d/docs/evals.md")
Check 'copies rust toolchain on empty dir' (Test-Path "$d/rust-toolchain.toml")
Check 'writes project name' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Name: My App')
Check 'writes purpose' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Purpose: A test app')
Check 'default stack is Rust' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Stack: Rust')

# 2. Node project: detects Node, skips Rust-only files
$d = NewDir; '{"name":"x"}' | Set-Content "$d/package.json"; Install $d
Check 'detects Node' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Stack: Node')
Check 'skips rust-toolchain for Node' (-not (Test-Path "$d/rust-toolchain.toml"))
Check 'skips ci.yml for Node' (-not (Test-Path "$d/.github/workflows/ci.yml"))
Check 'still copies agents for Node' (Test-Path "$d/.claude/agents/code-reviewer.md")

# 3. Never overwrites: existing CLAUDE.md kept, template saved beside it
$d = NewDir; 'mine' | Set-Content "$d/CLAUDE.md"; Install $d
Check 'keeps existing CLAUDE.md' ((Get-Content "$d/CLAUDE.md" -Raw).Trim() -eq 'mine')
Check 'saves template as CLAUDE.harness.md' (Test-Path "$d/CLAUDE.harness.md")

# 4. Existing agent file is not overwritten
$d = NewDir; New-Item -ItemType Directory "$d/.claude/agents" -Force | Out-Null; 'custom' | Set-Content "$d/.claude/agents/developer.md"; Install $d
Check 'keeps existing agent file' ((Get-Content "$d/.claude/agents/developer.md" -Raw).Trim() -eq 'custom')

# 5. Git repo: tells the user to commit the new files first; no git, no note
function InstallOut($d, $extra = @{}) {
  $a = @{ Target = $d; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = '' }
  foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }
  (& (Join-Path $Root 'install.ps1') @a 6>&1 | Out-String)
}
$d = NewDir; New-Item -ItemType Directory "$d/.git" | Out-Null
Check 'tells a git user to commit first' ((InstallOut $d) -match 'Commit the new harness files')
$d = NewDir
Check 'no commit note without git' (-not ((InstallOut $d) -match 'Commit the new harness files'))

# 6. Second run in a set-up project: no questions, answers kept, nothing overwritten
$d = NewDir; Install $d @{ Name = 'First' }
Add-Content "$d/CLAUDE.md" 'my own note'
$out = InstallOut $d @{ Name = 'Second' }
$text = Get-Content "$d/CLAUDE.md" -Raw
Check 'second run does not ask the questions' (-not ($out -match 'A few questions'))
Check 'second run says setup was found' ($out -match 'Already set up')
Check 'second run keeps the first answers' (($text -match 'Name: First') -and -not ($text -match 'Name: Second'))
Check 'second run leaves one Project section' (([regex]::Matches($text, '(?m)^## Project\s*$')).Count -eq 1)
Check 'second run keeps the user own edits' ($text -match 'my own note')
Check 'second run does not write CLAUDE.harness.md' (-not (Test-Path "$d/CLAUDE.harness.md"))

# A Project section added by hand also counts as set up
$d = NewDir; "# Mine`n`n## Project`n- Name: Hand" | Set-Content "$d/CLAUDE.md"
$out = InstallOut $d
Check 'a hand-written Project section counts as set up' (($out -match 'Already set up') -and -not (Test-Path "$d/CLAUDE.harness.md"))

# -Reconfigure asks again and replaces only the Project section
$d = NewDir; Install $d @{ Name = 'First' }
Add-Content "$d/CLAUDE.md" "`n## Later section`nkeep me"
Install $d @{ Name = 'Third'; Reconfigure = $true }
$text = Get-Content "$d/CLAUDE.md" -Raw
Check '-Reconfigure replaces the answers' (($text -match 'Name: Third') -and -not ($text -match 'Name: First'))
Check '-Reconfigure leaves one Project section' (([regex]::Matches($text, '(?m)^## Project\s*$')).Count -eq 1)
Check '-Reconfigure keeps the sections around it' (($text -match 'keep me') -and ($text -match '(?m)^## Always'))

# 7. Missing target dir is rejected
$threw = $false; try { Install (Join-Path ([IO.Path]::GetTempPath()) 'nonexistent-xyz') } catch { $threw = $true }
Check 'rejects missing dir' $threw

"$script:pass passed, $script:fail failed"
if ($script:fail -gt 0) { exit 1 }
