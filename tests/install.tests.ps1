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

# A Project section copied by hand from the installer's output counts as set up
$d = NewDir; Install $d @{ Name = 'First' }
$all = Get-Content "$d/CLAUDE.md" -Raw
$block = $all.Substring($all.IndexOf("## Project"))
"# Mine`n`n$block" | Set-Content "$d/CLAUDE.md"
$out = InstallOut $d
Check 'a Project section copied from the installer counts as set up' (($out -match 'Already set up') -and -not (Test-Path "$d/CLAUDE.harness.md"))

# A plain Project heading from the user's own CLAUDE.md is not setup: the harness rules still arrive
$d = NewDir; "# Mine`n`n## Project`n- Name: Hand" | Set-Content "$d/CLAUDE.md"
$out = InstallOut $d
Check 'a plain Project heading is not treated as set up' (-not ($out -match 'Already set up') -and (Test-Path "$d/CLAUDE.harness.md"))

# A Project heading only inside a code fence does not count
$d = NewDir; ('# Mine', '', '```', '## Project', '- The commands above override the default', '```') -join "`n" | Set-Content "$d/CLAUDE.md"
Check 'a fenced Project heading is not setup' (-not ((InstallOut $d) -match 'Already set up'))

# A lower-case heading does not count (same as the bash installer)
$d = NewDir; ('# Mine', '', '## project', '- The commands above override the default') -join "`n" | Set-Content "$d/CLAUDE.md"
Check 'a lower-case project heading is not setup' (-not ((InstallOut $d) -match 'Already set up'))

# CRLF CLAUDE.md is seen as set up
$d = NewDir; Install $d @{ Name = 'First' }
[IO.File]::WriteAllText("$d/CLAUDE.md", ((Get-Content "$d/CLAUDE.md" -Raw) -replace "`r?`n", "`r`n"))
Check 'a CRLF CLAUDE.md is seen as set up' ((InstallOut $d) -match 'Already set up')

# -Reconfigure asks again and replaces only the Project section
$d = NewDir; Install $d @{ Name = 'First' }
Add-Content "$d/CLAUDE.md" "`n## Later section`nkeep me"
Install $d @{ Name = 'Third'; Reconfigure = $true }
$text = Get-Content "$d/CLAUDE.md" -Raw
Check '-Reconfigure replaces the answers' (($text -match 'Name: Third') -and -not ($text -match 'Name: First'))
Check '-Reconfigure leaves one Project section' (([regex]::Matches($text, '(?m)^## Project\s*$')).Count -eq 1)
Check '-Reconfigure keeps the sections around it' (($text -match 'keep me') -and ($text -match '(?m)^## Always'))

# -Reconfigure keeps the user's own lines inside and after the Project section, and ignores fences
$d = NewDir; Install $d @{ Name = 'First' }
Add-Content "$d/CLAUDE.md" ("my own note`n### Extra rules`n- never deploy on friday`n`n" + '```' + "`n## Project`nexample`n" + '```' + "`nlast line")
Install $d @{ Name = 'Fifth'; Reconfigure = $true }
$text = Get-Content "$d/CLAUDE.md" -Raw
Check '-Reconfigure keeps the user own lines under Project' (($text -match 'my own note') -and ($text -match 'never deploy on friday'))
Check '-Reconfigure leaves a fenced Project heading and the text after it' (($text -match '(?m)^example\s*$') -and ($text -match 'last line'))
Check '-Reconfigure writes the new answers once' (([regex]::Matches($text, 'Name: Fifth')).Count -eq 1 -and -not ($text -match 'Name: First'))

# A leftover CLAUDE.harness.md does not stop -Reconfigure
$d = NewDir; Install $d @{ Name = 'First' }
'old' | Set-Content "$d/CLAUDE.harness.md"
Install $d @{ Name = 'Sixth'; Reconfigure = $true }
Check 'a leftover CLAUDE.harness.md does not block -Reconfigure' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Name: Sixth')

# Setup is judged on the first Project section only
$d = NewDir; Install $d @{ Name = 'First' }
$all = Get-Content "$d/CLAUDE.md" -Raw
"# Mine`n`n## Project`nmy notes`n`n$all" | Set-Content "$d/CLAUDE.md"
Check 'a user Project heading before the installer one is not setup' (-not ((InstallOut $d) -match 'Already set up'))

# CRLF stays CRLF after -Reconfigure
$d = NewDir; Install $d @{ Name = 'First' }
[IO.File]::WriteAllText("$d/CLAUDE.md", ((Get-Content "$d/CLAUDE.md" -Raw) -replace "`r?`n", "`r`n"))
Install $d @{ Name = 'Crlf'; Reconfigure = $true }
$raw = [IO.File]::ReadAllText("$d/CLAUDE.md")
Check '-Reconfigure keeps every line CRLF' (($raw -match 'Name: Crlf') -and -not ($raw -match "[^`r]`n"))

# CLAUDE.harness.md that already exists is kept, not overwritten
$d = NewDir; 'mine' | Set-Content "$d/CLAUDE.md"; 'old harness' | Set-Content "$d/CLAUDE.harness.md"
Install $d
Check 'an existing CLAUDE.harness.md is not overwritten' ((Get-Content "$d/CLAUDE.harness.md" -Raw).Trim() -eq 'old harness')

# 7. Missing target dir is rejected
$threw = $false; try { Install (Join-Path ([IO.Path]::GetTempPath()) 'nonexistent-xyz') } catch { $threw = $true }
Check 'rejects missing dir' $threw

"$script:pass passed, $script:fail failed"
if ($script:fail -gt 0) { exit 1 }
