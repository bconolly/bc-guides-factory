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
Check 'copies steward skill' (Test-Path "$d/.claude/skills/steward/SKILL.md")
$sec = "$d/docs/plan/security.md"
$secText = if (Test-Path $sec) { Get-Content $sec -Raw } else { '' }
Check 'copies STRIDE and security questions' (($secText -match '(?m)^## Authentication') -and ($secText -match '(?m)^## Authorisation') -and ($secText -match '(?m)^## Roles'))
Check 'copies plan gate hook and settings' ((Test-Path "$d/.claude/hooks/plan-gate.sh") -and (Test-Path "$d/.claude/settings.json"))
Check 'copies plan template' (Test-Path "$d/docs/plan/plan.md")
Check 'copies evals' (Test-Path "$d/docs/evals.md")
Check 'copies deferred findings table' (Test-Path "$d/docs/plan/deferred.md")
Check 'copies decision page template' (Test-Path "$d/docs/plan/decisions/decision-page.html")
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

# Symlinked CLAUDE.md that is set up is not asked again (skipped where links cannot be made)
$d = NewDir; Install $d @{ Name = 'First' }
$linked = $true
try { Move-Item "$d/CLAUDE.md" "$d/real.md"; New-Item -ItemType SymbolicLink -Path "$d/CLAUDE.md" -Target "$d/real.md" -ErrorAction Stop | Out-Null } catch { $linked = $false }
if ($linked) {
  Check 'a symlinked CLAUDE.md that is set up is not asked again' ((InstallOut $d) -match 'Already set up')
  $threw = $false; try { Install $d @{ Name = 'Z'; Reconfigure = $true } } catch { $threw = $true }
  Check '-Reconfigure refuses a symlinked CLAUDE.md' ($threw -and ((Get-Content "$d/real.md" -Raw) -match 'Name: First'))
} else { 'skip symlink checks (cannot create a symbolic link here)' }

# --- Commit at install (BC, 24/11/2026): on yes, only the files the installer wrote ---
$env:GIT_AUTHOR_NAME = 't'; $env:GIT_AUTHOR_EMAIL = 't@example.com'; $env:GIT_COMMITTER_NAME = 't'; $env:GIT_COMMITTER_EMAIL = 't@example.com'
function G($r, [string[]]$a) { $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'; try { & git -C $r @a 2>&1 } finally { $ErrorActionPreference = $old } }
function NewRepo { $r = NewDir; G $r @('init', '-q') | Out-Null; G $r @('config', 'commit.gpgsign', 'false') | Out-Null; 'base' | Set-Content "$r/base.txt"; G $r @('add', '-A') | Out-Null; G $r @('commit', '-qm', 'base') | Out-Null; $r }
function Count($r) { [int]("$(G $r @('rev-list', '--count', 'HEAD'))".Trim()) }
if (Get-Command git -ErrorAction SilentlyContinue) {
  $d = NewRepo; 'mine' | Set-Content "$d/notes.txt"
  $out = InstallOut $d @{ CommitAnswer = '' }
  $tracked = "$(G $d @('ls-files'))"
  Check 'commits the installed files on Enter (yes)' (($tracked -match '\.claude/settings\.json') -and ($tracked -match 'CLAUDE\.md'))
  Check "does not commit the user's untracked file" (($tracked -notmatch 'notes\.txt') -and ("$(G $d @('status', '--porcelain'))" -match '\?\? notes\.txt'))
  Check 'the commit message says what it is' ("$(G $d @('log', '--format=%s'))" -match 'BC Guides harness')
  Check 'the installer makes four commits, part N of 4' ((@(G $d @('log', '--format=%s')) | Where-Object { $_ -match 'part [1-4] of 4\)' }).Count -eq 4)
  $p1 = "$(G $d @('show', '--name-only', '--format=', 'HEAD~3'))"; $p2 = "$(G $d @('show', '--name-only', '--format=', 'HEAD~2'))"; $p3 = "$(G $d @('show', '--name-only', '--format=', 'HEAD~1'))"
  Check 'part 1 is the agents and .github, part 2 the skills, part 3 the hooks' (($p1 -match '\.claude/agents/') -and ($p1 -match '\.github/') -and ($p1 -notmatch '\.claude/skills/') -and ($p2 -match '\.claude/skills/steward/') -and ($p3 -match '\.claude/hooks/'))
  Check 'says what it committed' ($out -cmatch 'Committed \d')

  # The template grows (BC, 24/11/2026): the installer adds commits instead of breaking the CI size check
  $g2 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g2; Copy-Item (Join-Path $Root 'template') (Join-Path $g2 'template') -Recurse
  1..300 | ForEach-Object { "line $_" } | Set-Content "$g2/template/.claude/skills/steward/big-a.md"
  1..350 | ForEach-Object { "line $_" } | Set-Content "$g2/template/docs/big-b.md"
  1..900 | ForEach-Object { "line $_" } | Set-Content "$g2/template/.claude/skills/security-audit/big-c.md"
  1..450 | ForEach-Object { "line $_" } | Set-Content "$g2/template/Cargo.lock"
  [IO.File]::WriteAllBytes("$g2/template/docs/blob.bin", (New-Object byte[] 3000))
  $d = NewRepo; $base = "$(G $d @('rev-parse', 'HEAD'))".Trim()
  $a = @{ Target = $d; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = ''; CommitAnswer = '' }
  $out = (& (Join-Path $g2 'install.ps1') @a 6>&1 | Out-String)
  $n = [int]("$(G $d @('rev-list', '--count', "$base..HEAD"))".Trim())
  $big = 0
  foreach ($c in @(G $d @('rev-list', '--no-merges', "$base..HEAD"))) {
    $tot = 0
    foreach ($l in @(G $d @('show', '--numstat', '--format=', "$c", '--', ':(top)', ':(top,exclude).claude/skills/security-audit', ':(exclude)Cargo.lock'))) { if ("$l" -match '^(\d+)\s+(\d+)') { $tot += [int]$Matches[1] + [int]$Matches[2] } }
    if ($tot -gt 400) { $big++ }
  }
  Check 'a grown template: every commit still fits the limit' (($n -gt 0) -and ($big -eq 0))
  Check 'a grown template: more than four commits, numbered part N of M' (($n -gt 4) -and ("$(G $d @('log', '--format=%s', '-1'))" -match "part $n of $n\)"))
  Check 'a grown template: every file is committed, nothing left over' (("$(G $d @('status', '--porcelain'))".Trim() -eq '') -and ($out -cmatch 'Committed \d'))
  Check 'a grown template: security-audit, a lock file and a binary add no warning' (("$(G $d @('ls-files'))" -match 'security-audit/big-c\.md') -and ("$(G $d @('ls-files'))" -match 'Cargo\.lock') -and ($out -notmatch 'warning:'))
  1..450 | ForEach-Object { "line $_" } | Set-Content "$g2/template/docs/huge.md"
  $d = NewRepo; $a.Target = $d
  $out = (& (Join-Path $g2 'install.ps1') @a 6>&1 | Out-String)
  Check 'a single file over the limit is warned about by name' ($out -match 'warning: docs/huge\.md is 450 lines')

  $d = NewRepo; Install $d @{ CommitAnswer = 'n' }
  Check 'answer n does not commit' ((Count $d) -eq 1)
  $d = NewRepo; Install $d @{ NoCommit = $true }
  Check '-NoCommit does not commit' ((Count $d) -eq 1)
  $d = NewRepo; Install $d @{ Commit = $true }
  Check '-Commit commits without asking' ("$(G $d @('ls-files'))" -match '\.claude/settings\.json')
  $d = NewRepo; 'x' | Set-Content "$d/staged.txt"; G $d @('add', 'staged.txt') | Out-Null
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'staged changes: no commit, staged file untouched' (((Count $d) -eq 1) -and ("$(G $d @('diff', '--cached', '--name-only'))" -match 'staged\.txt') -and ($out -match 'staged'))
  $d = NewRepo; Install $d @{ Purpose = 'uses ghp_abcdefghijklmnopqrstuvwxyz0123456789AB'; CommitAnswer = '' }
  Check 'an answer that looks like a token stops the commit' ((Count $d) -eq 1)
  $d = NewRepo
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`necho refused >&2`nexit 1" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  $cnt = Count $d; $stg = "$(G $d @('diff', '--cached', '--name-only'))".Trim()
  Check 'a refusing pre-commit hook: no commit, nothing staged, says so' (($cnt -eq 1) -and ($stg -eq '') -and ($out -match 'Could not commit') -and ($out -cnotmatch 'Committed \d'))
  if (($cnt -ne 1) -or ($stg -ne '') -or ($out -notmatch 'Could not commit') -or ($out -cmatch 'Committed \d')) { Write-Host "DIAG count=$cnt staged=[$stg] output=[$out]" }
  Check 'the installed files stay after a refused commit' ((Test-Path "$d/.claude/settings.json") -and (Test-Path "$d/CLAUDE.md"))
  $d = NewRepo
  Set-Content "$d/.git/hooks/post-commit" -Value "#!/bin/sh`ngit reset -q --soft HEAD~1" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/post-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'a commit undone by a hook is detected and not called a success' (($out -match 'no longer there') -and ($out -cnotmatch 'Committed \d'))
  Check 'the undone commit leaves nothing staged' ("$(G $d @('diff', '--cached', '--name-only'))".Trim() -eq '')

  # A hook that refuses only part 3 (hooks): parts 1 and 2 stay committed and the message says so
  $d = NewRepo
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`nif git diff --cached --name-only | grep -q '^.claude/hooks/'; then echo 'no hooks please' >&2; exit 1; fi" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'a refusal on part 3 says parts 1 and 2 are committed and shows the reason' (($out -match '2 of 4 commits') -and ($out -match 'no hooks please') -and ("$(G $d @('ls-files'))" -match '\.claude/agents/') -and ("$(G $d @('ls-files'))" -match '\.claude/skills/steward/') -and ("$(G $d @('diff', '--cached', '--name-only'))".Trim() -eq ''))

  # A fresh repo with no commits: Committed, and no false hook warning
  $d = NewDir; G $d @('init', '-q') | Out-Null; G $d @('config', 'commit.gpgsign', 'false') | Out-Null
  $out = InstallOut $d @{ Commit = $true }
  Check 'a fresh repo says Committed and no false hook warning' (($out -cmatch 'Committed \d') -and ($out -notmatch 'A hook changed'))

  # A target below the top of the repo: no false warning, the user's files untouched
  $r = NewRepo; New-Item -ItemType Directory "$r/pkg/app" -Force | Out-Null; 'mine' | Set-Content "$r/mine.txt"
  $out = InstallOut "$r/pkg/app" @{ Commit = $true }
  Check 'a subfolder target commits cleanly' (($out -cmatch 'Committed \d') -and ($out -notmatch 'A hook changed') -and ("$(G $r @('ls-files'))" -match 'pkg/app/\.claude/settings\.json') -and ("$(G $r @('ls-files'))" -notmatch 'mine\.txt'))

  # A hook that adds the user's other files to the commit is reported
  $d = NewRepo; 'mine' | Set-Content "$d/mine.txt"
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`ngit add mine.txt" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'a hook that adds other files is reported, not called success' (($out -match 'A hook changed which files') -and ($out -cnotmatch 'Committed \d'))

  # Hooks see the same environment as always: a glob pathspec in a hook still matches, and the variable is not left set
  $d = NewRepo
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`nif [ -n `"`$(git diff --cached --name-only -- '*.sh')`" ]; then echo 'shell scripts need review' >&2; exit 1; fi" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  # The console wraps long lines, so compare with the whitespace collapsed.
  Check 'a hook that uses a glob pathspec still refuses the commit' ((($out | Out-String) -replace '\s+', ' ') -match 'shell scripts need review')
  Check 'GIT_LITERAL_PATHSPECS is not left set in the session' (-not $env:GIT_LITERAL_PATHSPECS)

  # -NoCommit wins over -Commit; an already tracked path is left out; ordinary words with sk- are not keys
  $d = NewRepo; Install $d @{ Commit = $true; NoCommit = $true }
  Check '-NoCommit wins when both are given' ((Count $d) -eq 1)
  $d = NewRepo; New-Item -ItemType Directory "$d/docs" | Out-Null; 'old' | Set-Content "$d/docs/evals.md"; G $d @('add', '-A') | Out-Null; G $d @('commit', '-qm', 'docs') | Out-Null; Remove-Item "$d/docs/evals.md"
  Install $d @{ CommitAnswer = '' }
  Check 'an already tracked path is left out of the commit' (("$(G $d @('show', 'HEAD:docs/evals.md'))".Trim() -eq 'old') -and ("$(G $d @('log', '--format=%s', '-n', '3'))" -match 'BC Guides harness'))
  $d = NewRepo; Install $d @{ Purpose = 'a risk-based-prioritisation-tool for teams'; CommitAnswer = '' }
  Check 'a word like risk-based-... is not taken for a key' ("$(G $d @('ls-files'))" -match 'CLAUDE\.md')

  # Secret patterns for this project's own key types
  $d = NewRepo; Install $d @{ Purpose = 'key sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123'; CommitAnswer = '' }
  Check 'an Anthropic style key stops the commit' ((Count $d) -eq 1)
  $d = NewRepo; Install $d @{ Purpose = 'key github_pat_abcdefghijklmnopqrstuvwxyz01'; CommitAnswer = '' }
  Check 'a fine-grained GitHub token stops the commit' ((Count $d) -eq 1)

  # A symlink that stands in for a parent folder is never written through (skipped where links cannot be made)
  $d = NewDir; $outDir = NewDir; $mk = $true
  try { New-Item -ItemType SymbolicLink -Path "$d/docs" -Target $outDir -ErrorAction Stop | Out-Null } catch { $mk = $false }
  if ($mk) { Install $d @{ NoCommit = $true }; Check 'a symlinked parent folder is skipped, nothing lands outside' (-not (Get-ChildItem $outDir -Force) -and (Test-Path "$d/.claude/settings.json")) }
} else { 'skip commit checks (git not found)' }

# 7. Missing target dir is rejected
$threw = $false; try { Install (Join-Path ([IO.Path]::GetTempPath()) 'nonexistent-xyz') } catch { $threw = $true }
Check 'rejects missing dir' $threw

# --- Base record (BC, 27/11/2026): the installer notes what it wrote, so -Upgrade can tell the owner's edits from old template text ---
$BaseDir = '.claude/harness-base'
$TmplDir = Join-Path $Root 'template'
function Sha($p) { $s = [Security.Cryptography.SHA256]::Create(); $fs = [IO.File]::OpenRead($p); try { ([BitConverter]::ToString($s.ComputeHash($fs)) -replace '-', '').ToLowerInvariant() } finally { $fs.Dispose(); $s.Dispose() } }
function Txt($p) { [IO.File]::ReadAllText($p) }
function Put($p, $t) { [IO.File]::WriteAllText($p, $t) }
function RelFiles($dir) { @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($dir.Length).TrimStart('\', '/') -replace '\\', '/' }) }
$nrep = @(RelFiles $TmplDir | Where-Object { $_ -cmatch '^(\.claude/|\.github/scripts/|\.github/workflows/ci\.yml$)' }).Count
$d = NewDir; Install $d @{ NoCommit = $true }
$mfl = if (Test-Path "$d/$BaseDir/manifest.sha256") { @([IO.File]::ReadAllLines("$d/$BaseDir/manifest.sha256")) } else { @() }
Check 'base: a fresh install writes the template CLAUDE.md and a manifest' ((Test-Path "$d/$BaseDir/CLAUDE.md") -and ((Sha "$d/$BaseDir/CLAUDE.md") -ceq (Sha "$TmplDir/CLAUDE.md")) -and ($mfl.Count -gt 0))
Check 'base: the manifest has one line per replace-set file with the template hash, and not itself' (($mfl.Count -eq $nrep) -and ($mfl -ccontains ((Sha "$TmplDir/.claude/agents/developer.md") + '  .claude/agents/developer.md')) -and (@($mfl | Where-Object { $_ -cmatch '  \.github/workflows/ci\.yml$' }).Count -eq 1) -and (@($mfl | Where-Object { $_ -cmatch 'harness-base|  docs/' }).Count -eq 0))
$d = NewDir; '{"name":"x"}' | Set-Content "$d/package.json"; New-Item -ItemType Directory "$d/.claude/agents" -Force | Out-Null; Put "$d/.claude/agents/developer.md" "custom`n"
Install $d @{ NoCommit = $true }
$mft = Txt "$d/$BaseDir/manifest.sha256"
Check 'base: ci.yml is left out for Node, and a file the owner already had is not recorded' (($mft -notmatch 'ci\.yml') -and ($mft -notmatch 'agents/developer\.md') -and ($mft -match 'agents/judge\.md'))
$d = NewDir; Install $d @{ NoCommit = $true }; Remove-Item "$d/$BaseDir" -Recurse -Force
Install $d @{ Name = 'R'; Reconfigure = $true; NoCommit = $true }
Check 'base: -Reconfigure alone does not write a base' (-not (Test-Path "$d/$BaseDir"))
if (Get-Command git -ErrorAction SilentlyContinue) {
  $d = NewRepo; Install $d @{ CommitAnswer = '' }
  $tr = "$(G $d @('ls-files'))"
  Check 'base: the base files are committed with the rest, nothing left over' (($tr -match 'harness-base/CLAUDE\.md') -and ($tr -match 'harness-base/manifest\.sha256') -and ("$(G $d @('status', '--porcelain'))".Trim() -eq ''))
}

# A plain re-run in a set-up project records the template files it adds, so a later -Upgrade can replace them
$g3 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g3; Copy-Item $TmplDir (Join-Path $g3 'template') -Recurse
Put "$g3/template/.claude/agents/extra.md" "extra v1`n"
$d = NewDir; Install $d @{ NoCommit = $true }; $baseKept = Sha "$d/$BaseDir/CLAUDE.md"
Put "$d/.claude/agents/mine.md" "my agent`n"; Put "$d/.claude/agents/developer.md" "my edit`n"
$tc = Txt "$g3/template/CLAUDE.md"; Put "$g3/template/CLAUDE.md" ($tc -replace '(?m)^(- Never add a dependency[^\r\n]*)', "`$1`n- a rule from a newer template")
& (Join-Path $g3 'install.ps1') -Target $d -NoCommit | Out-Null
$mft = Txt "$d/$BaseDir/manifest.sha256"
Check 'plain re-run: the new template file is copied and recorded, nothing the owner edited is recorded as the template' (((Txt "$d/.claude/agents/extra.md").Trim() -ceq 'extra v1') -and ($mft -match ((Sha "$d/.claude/agents/extra.md") + '  \.claude/agents/extra\.md')) -and ($mft -match ((Sha "$TmplDir/.claude/agents/developer.md") + '  \.claude/agents/developer\.md')) -and ($mft -notmatch 'mine\.md'))
Check 'plain re-run: the base CLAUDE.md is not advanced, so a later upgrade still adds the new rule' ((Sha "$d/$BaseDir/CLAUDE.md") -ceq $baseKept)
$d = NewDir; Install $d @{ NoCommit = $true }; Remove-Item "$d/$BaseDir" -Recurse -Force
Install $d @{ NoCommit = $true }
Check 'plain re-run: a project with no base does not get one' (-not (Test-Path "$d/$BaseDir"))

# --- Upgrade (-Upgrade): an old install is brought up to the current template ---
function BaseInstall($d) { Install $d @{ NoCommit = $true } }
function OldInstall($d) { BaseInstall $d; Remove-Item "$d/$BaseDir" -Recurse -Force }  # a project installed before the base record existed
# Up: runs the upgrade with CLAUDECODE unset (or $cc), and returns what it printed and what it threw.
function Up($d, $extra = @{}, $cc = $null) {
  $a = @{ Target = $d; Upgrade = $true }
  foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }
  $lines = New-Object System.Collections.Generic.List[string]; $err = ''
  $old = $env:CLAUDECODE; $env:CLAUDECODE = $cc
  try { & (Join-Path $Root 'install.ps1') @a 6>&1 | ForEach-Object { $lines.Add("$_") } } catch { $err = $_.Exception.Message } finally { $env:CLAUDECODE = $old }
  $out = ($lines -join "`n")
  [pscustomobject]@{ Out = $out; Err = $err; Threw = ($err -ne ''); All = "$out`n$err" }
}
function BackupOf($d) { $b = Get-ChildItem "$d/.harness-backup" -Directory -ErrorAction SilentlyContinue | Select-Object -First 1; if ($b) { $b.FullName } else { '' } }
function ShaText($t) { $s = [Security.Cryptography.SHA256]::Create(); try { ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($t))) -replace '-', '').ToLowerInvariant() } finally { $s.Dispose() } }
# Age: the file holds old template text, and the base remembers it (the template moved on since).
function Age($d, $rel, $text) {
  Put "$d/$rel" "$text`n"; $mp = "$d/$BaseDir/manifest.sha256"
  $new = @([IO.File]::ReadAllLines($mp) | ForEach-Object { if ($_.EndsWith("  $rel", [StringComparison]::Ordinal)) { (Sha "$d/$rel") + "  $rel" } else { $_ } })
  Put $mp (($new -join "`n") + "`n")
}
function DropMf($d, $rel) { $mp = "$d/$BaseDir/manifest.sha256"; Put $mp ((@([IO.File]::ReadAllLines($mp) | Where-Object { -not $_.EndsWith("  $rel", [StringComparison]::Ordinal) }) -join "`n") + "`n") }
function SetStack($d, $v) { Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^- Stack: [^\r\n]*', "- Stack: $v") }
function IsLinkT($p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; ($null -ne $i) -and ($i.LinkType -eq 'SymbolicLink') }
$canLink = $true; $lt = NewDir
try { New-Item -ItemType SymbolicLink -Path "$lt/l" -Target $lt -ErrorAction Stop | Out-Null } catch { $canLink = $false }

$d = NewDir; OldInstall $d
Put "$d/.claude/agents/developer.md" "old developer`n"; Put "$d/.claude/agents/my-agent.md" "mine`n"; Put "$d/.claude/hooks/my-hook.sh" "my hook`n"
Add-Content "$d/docs/plan/plan.md" 'my plan'; Add-Content "$d/docs/evals.md" 'my evals'; Add-Content "$d/docs/plan/deferred.md" 'my deferred'
Remove-Item "$d/.claude/agents/judge.md"
$keep = @{}; foreach ($f in @('docs/plan/plan.md', 'docs/evals.md', 'docs/plan/deferred.md')) { $keep[$f] = Sha "$d/$f" }
$r = Up $d; $b = BackupOf $d
Check 'upgrade replaces a stale agent file' ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md"))
Check 'upgrade keeps the old copy in a timestamped backup folder' (($b -ne '') -and ((Txt "$b/.claude/agents/developer.md").Trim() -ceq 'old developer'))
Check 'upgrade adds a missing template file' (((Sha "$TmplDir/.claude/agents/judge.md") -ceq (Sha "$d/.claude/agents/judge.md")) -and ($r.Out -cmatch '(?m)^  added \.claude/agents/judge\.md$'))
Check 'upgrade says what it replaced and the summary' ((-not $r.Threw) -and ($r.Out -cmatch '(?m)^  replaced \.claude/agents/developer\.md$') -and ($r.Out -cmatch '(?m)^Upgrade: 1 replaced, 1 added, \d+ unchanged\.$'))
Check 'upgrade names the backup folder and warns about the replaced file' ($r.Out.Contains((Split-Path -Leaf $b)) -and ($r.Out -cmatch 'your copy is in'))
Check "upgrade leaves the owner's own agent and hook alone" (((Txt "$d/.claude/agents/my-agent.md").Trim() -ceq 'mine') -and ((Txt "$d/.claude/hooks/my-hook.sh").Trim() -ceq 'my hook') -and -not (Test-Path "$b/.claude/agents/my-agent.md"))
Check 'upgrade notes the files in .claude that are not in the template' ($r.Out -cmatch 'Note: 2 files in \.claude/')
Check 'upgrade never touches the plan, evals or deferred findings' ((@($keep.Keys | Where-Object { (Sha "$d/$_") -cne $keep[$_] }).Count) -eq 0)
Check 'upgrade ends by telling the user to start a new session' ($r.Out -cmatch '(?m)^Done\. Upgrade finished\. Start Claude Code in a new session so it picks up the new agents and hooks\.$')
$r2 = Up $d
Check 'a second upgrade changes nothing and says so' (($r2.Out -cmatch '(?m)^Already up to date\.$') -and ($r2.Out -cmatch '(?m)^Upgrade: 0 replaced, 0 added,') -and (@(Get-ChildItem "$d/.harness-backup" -Directory).Count -eq 1))
$d = NewDir; BaseInstall $d; $r = Up $d
Check 'an up to date project gets no backup folder' ((-not (Test-Path "$d/.harness-backup")) -and ($r.Out -cmatch 'Already up to date'))

$d = NewDir; OldInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"
$r = Up $d @{} '1'
Check 'upgrade refuses inside Claude Code, changes nothing' ($r.Threw -and ($r.Err -match 'own terminal') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale') -and -not (Test-Path "$d/.harness-backup"))
$r = Up $d @{} ''
Check 'an empty CLAUDECODE does not block the upgrade' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")))
$d = NewDir; $r = Up $d
Check 'upgrade refuses a project that is not set up' ($r.Threw -and ($r.Err -match 'Not set up yet\. Run the installer without -Upgrade first\.') -and -not (Test-Path "$d/.claude"))
$d = NewDir; OldInstall $d; $r = Up $d @{ Reconfigure = $true }
Check '-Upgrade with -Reconfigure is an error' ($r.Threw -and ($r.Err -match 'cannot be used together'))

if ($canLink) {
  $d = NewDir; OldInstall $d; $o = NewDir; Copy-Item "$d/.claude/agents/*" $o; Put "$o/developer.md" "stale`n"
  Remove-Item "$d/.claude/agents" -Recurse -Force; New-Item -ItemType SymbolicLink -Path "$d/.claude/agents" -Target $o | Out-Null
  $r = Up $d
  Check 'a symlinked parent folder is skipped and nothing lands outside' (((Txt "$o/developer.md").Trim() -ceq 'stale') -and ($r.Out -cmatch 'skipped \.claude/agents/developer\.md \(a parent folder is a symbolic link\)') -and -not (Test-Path "$d/.harness-backup"))
  $d = NewDir; OldInstall $d; Put "$d/victim.txt" "victim`n"; Remove-Item "$d/.claude/agents/judge.md"
  New-Item -ItemType SymbolicLink -Path "$d/.claude/agents/judge.md" -Target "$d/victim.txt" | Out-Null
  $r = Up $d
  Check 'a symlinked file is skipped, not written through' (((Txt "$d/victim.txt").Trim() -ceq 'victim') -and (IsLinkT "$d/.claude/agents/judge.md") -and ($r.Out -cmatch 'skipped \.claude/agents/judge\.md \(is a symbolic link\)'))
  $d = NewDir; OldInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"; $e = NewDir
  New-Item -ItemType SymbolicLink -Path "$d/.harness-backup" -Target $e | Out-Null
  $r = Up $d
  Check 'a symlinked .harness-backup stops the upgrade before anything changes' ($r.Threw -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale') -and (@(Get-ChildItem $e -Force).Count -eq 0))
  $d = NewDir; OldInstall $d; Move-Item "$d/CLAUDE.md" "$d/real.md"; New-Item -ItemType SymbolicLink -Path "$d/CLAUDE.md" -Target "$d/real.md" | Out-Null
  Put "$d/.claude/agents/developer.md" "stale`n"; $r = Up $d
  Check 'a symlinked CLAUDE.md stops the upgrade, nothing changed' ($r.Threw -and ($r.Err -match 'symbolic link') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale') -and -not (Test-Path "$d/.harness-backup"))
} else { 'skip upgrade symlink checks (cannot create a symbolic link here)' }

$d = NewDir; '{"name":"x"}' | Set-Content "$d/package.json"; BaseInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"; Remove-Item "$d/$BaseDir" -Recurse -Force
$r = Up $d
Check 'Node stack: the agents are upgraded but ci.yml and rust-toolchain are not created' (((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and -not (Test-Path "$d/.github/workflows/ci.yml") -and -not (Test-Path "$d/rust-toolchain.toml"))
New-Item -ItemType Directory "$d/.github/workflows" -Force | Out-Null; Put "$d/.github/workflows/ci.yml" "my ci`n"; Up $d | Out-Null
Check 'Node stack: an existing ci.yml is not touched' ((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'my ci')
$d = NewDir; OldInstall $d; Put "$d/.github/workflows/ci.yml" "old ci`n"; Put "$d/.github/scripts/check-commit-size.sh" "old script`n"; Up $d | Out-Null
Check 'Rust stack: ci.yml and the CI scripts are replaced' (((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml")) -and ((Sha "$TmplDir/.github/scripts/check-commit-size.sh") -ceq (Sha "$d/.github/scripts/check-commit-size.sh")))

# --- Upgrade reads the stack from the Project section, and falls back to file detection only without it ---
$d = NewDir; Install $d @{ Stack = 'Python'; NoCommit = $true }; Remove-Item "$d/$BaseDir" -Recurse -Force
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^## Project\r?$', "## Project`n``````n- Stack: Node`n``````")
New-Item -ItemType Directory "$d/.github/workflows" -Force | Out-Null; Put "$d/.github/workflows/ci.yml" "old ci`n"; Put "$d/.claude/agents/developer.md" "stale`n"
$r = Up $d
Check 'stack: a recorded Python stack keeps ci.yml, and a fenced Stack line is ignored' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and ($r.Out -cmatch 'skipped \.github/workflows/ci\.yml \(Rust only\)'))
$d = NewDir; OldInstall $d; Put "$d/package.json" '{"name":"x"}'; Put "$d/.github/workflows/ci.yml" "old ci`n"; Up $d | Out-Null
Check 'stack: a recorded Rust stack wins over a package.json at the root' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; OldInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^- Stack: [^\r\n]*\r?\n', ''); Put "$d/package.json" '{"name":"x"}'; Put "$d/.github/workflows/ci.yml" "old ci`n"; Up $d | Out-Null
Check 'stack: with no Stack line it falls back to detection (Node, so ci.yml is kept)' ((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci')
$d = NewDir; Install $d @{ Stack = 'Rust + TypeScript (Workers)'; NoCommit = $true }
Check 'stack: a Rust + TypeScript install records ci.yml in the manifest' ((Txt "$d/$BaseDir/manifest.sha256") -match '  \.github/workflows/ci\.yml')
Age $d .github/workflows/ci.yml 'old ci'; $r = Up $d
Check "stack: 'Rust + TypeScript (Workers)' upgrades ci.yml" (((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml")) -and ($r.Out -cnotmatch 'Rust only'))
$d = NewDir; OldInstall $d; SetStack $d 'Go'; Put "$d/.github/workflows/ci.yml" "old ci`n"; $r = Up $d
Check 'stack: a Go stack with no base and a ci.yml that is not Rust leaves ci.yml alone' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ($r.Out -cmatch 'skipped \.github/workflows/ci\.yml \(Rust only\)'))
$d = NewDir; BaseInstall $d; SetStack $d 'Go'; Age $d .github/workflows/ci.yml 'old ci'; Up $d | Out-Null
Check 'stack: ci.yml in the manifest means it is upgraded whatever the Stack line says' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; OldInstall $d; SetStack $d 'Go'; Put "$d/.github/workflows/ci.yml" "run: cargo test`n"; Up $d | Out-Null
Check 'stack: a ci.yml that runs cargo is the Rust one, so it is upgraded' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; OldInstall $d; SetStack $d 'Trustless Go'; Put "$d/.github/workflows/ci.yml" "old ci`n"; $r = Up $d
Check 'stack: a word that merely contains rust (Trustless) is not Rust' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ($r.Out -cmatch 'skipped \.github/workflows/ci\.yml \(Rust only\)'))
$d = NewDir; OldInstall $d; SetStack $d 'rust/Workers'; Put "$d/.github/workflows/ci.yml" "old ci`n"; Up $d | Out-Null
Check 'stack: rust as a word (lower case, next to a slash) is Rust' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; BaseInstall $d; SetStack $d ('Go' + [char]27 + '[31mred'); $r = Up $d
Check 'stack: a control character in the recorded Stack line is not printed' (($r.Out -cmatch 'Stack: Go') -and -not $r.Out.Contains([string][char]27))

# --- Upgrade with a base: the owner's edits are kept, old template text is replaced ---
$d = NewDir; BaseInstall $d
Age $d .claude/agents/developer.md 'old developer'
Age $d .claude/agents/security-reviewer.md 'old reviewer'; Put "$d/.claude/agents/security-reviewer.md" "my edit`n"; Remove-Item "$d/.claude/agents/judge.md"
Remove-Item "$d/.claude/agents/reader.md"; DropMf $d .claude/agents/reader.md
Add-Content "$d/docs/evals.md" 'my evals'; $evKeep = Sha "$d/docs/evals.md"
$r = Up $d; $b = BackupOf $d; $inc = "$b/incoming/.claude/agents/security-reviewer.md"
Check 'base: a file the owner never edited is replaced, with a backup' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and ((Txt "$b/.claude/agents/developer.md").Trim() -ceq 'old developer'))
Check 'base: a file the owner edited is kept, and the new version is in backup/incoming' (((Txt "$d/.claude/agents/security-reviewer.md").Trim() -ceq 'my edit') -and ((Sha "$TmplDir/.claude/agents/security-reviewer.md") -ceq (Sha $inc)) -and ($r.Out -cmatch '(?m)^  kept \.claude/agents/security-reviewer\.md \(differs from the recorded base\) \(\d+ lines differ\), new version in '))
Check 'base: a file the owner removed is not added back, and is reported' ((-not (Test-Path "$d/.claude/agents/judge.md")) -and ($r.Out -cmatch '(?m)^  left out \.claude/agents/judge\.md \(you removed it\)$'))
Check 'base: a file new to the template is added' (((Sha "$TmplDir/.claude/agents/reader.md") -ceq (Sha "$d/.claude/agents/reader.md")) -and ($r.Out -cmatch '(?m)^  added \.claude/agents/reader\.md$'))
Check 'base: the summary counts replaced, added, kept and left out' ($r.Out -cmatch '(?m)^Upgrade: 1 replaced, 1 added, 1 kept \(differ from the recorded base\), 1 left out \(you removed them\), \d+ unchanged\.$')
$mft = (Txt "$d/$BaseDir/manifest.sha256")
Check "base: the manifest keeps the old lines for kept and removed files, and never the owner's hash" (($mft -cmatch '  \.claude/agents/judge\.md') -and ($mft.Contains((ShaText "old reviewer`n") + '  .claude/agents/security-reviewer.md')) -and ($mft.Contains((Sha "$TmplDir/.claude/agents/developer.md") + '  .claude/agents/developer.md')) -and ($mft.Contains((Sha "$TmplDir/.claude/agents/reader.md") + '  .claude/agents/reader.md')))
Check 'base: docs the owner edited are not touched' ((Sha "$d/docs/evals.md") -ceq $evKeep)
$r2 = Up $d
Check 'base: a second upgrade still keeps the edit and leaves out the removal' ((-not $r2.Threw) -and ((Txt "$d/.claude/agents/security-reviewer.md").Trim() -ceq 'my edit') -and ($r2.Out -cmatch 'kept \.claude/agents/security-reviewer\.md') -and ($r2.Out -cmatch 'left out \.claude/agents/judge\.md') -and -not (Test-Path "$d/.claude/agents/judge.md"))
$d = NewDir; BaseInstall $d; Put "$d/.claude/agents/developer.md" "my edit`n"; DropMf $d .claude/agents/developer.md; $r = Up $d
Check 'base: an edited file with no manifest line is unknown, so it is kept' (((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'my edit') -and ($r.Out -cmatch 'kept \.claude/agents/developer\.md'))
$d = NewDir; BaseInstall $d; Age $d .claude/agents/developer.md 'old developer'; Put "$d/.claude/agents/developer.md" "my edit`n"; $r = Up $d; $b = BackupOf $d
Check 'base: only kept files: the backup holds the incoming copy and nothing else' (($b -ne '') -and (Test-Path "$b/incoming/.claude/agents/developer.md") -and -not (Test-Path "$b/.claude/agents/developer.md"))
$d = NewDir; OldInstall $d; Put "$d/.claude/agents/developer.md" "old developer`n"; Put "$d/.claude/agents/security-reviewer.md" "my edit`n"; Remove-Item "$d/.claude/agents/judge.md"
$r = Up $d; $b = BackupOf $d
Check 'no base: differing files are replaced as before, with the warning, and a missing file is added again' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/security-reviewer.md") -ceq (Sha "$d/.claude/agents/security-reviewer.md")) -and ((Txt "$b/.claude/agents/security-reviewer.md").Trim() -ceq 'my edit') -and (Test-Path "$d/.claude/agents/judge.md") -and ($r.Out -cmatch 'your copy is in') -and ($r.Out -cnotmatch 'kept \.claude'))
Check 'no base: the first upgrade creates the base from the new template files' (((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/$BaseDir/CLAUDE.md")) -and ((Txt "$d/$BaseDir/manifest.sha256").Contains((Sha "$TmplDir/.claude/agents/developer.md") + '  .claude/agents/developer.md')) -and (@([IO.File]::ReadAllLines("$d/$BaseDir/manifest.sha256")).Count -eq $nrep))
$d = NewDir; OldInstall $d; $r = Up $d
Check 'no base and nothing to replace: the base is still created, and it is said' ((Test-Path "$d/$BaseDir/manifest.sha256") -and ($r.Out -cmatch 'wrote \.claude/harness-base/manifest\.sha256'))
$d = NewDir; OldInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"; $r = Up $d
Check 'base: the base folder is not counted as the owner files' ($r.Out -cnotmatch '(?m)^Note:')

# An owner edited file whose template side has not moved is not a change: no copy, no backup folder
$d = NewDir; BaseInstall $d; Put "$d/.claude/agents/developer.md" "my edit`n"
$o1 = Up $d; $o2 = Up $d; $o3 = Up $d
Check 'unchanged template: three upgrades in a row make no backup folder and the last says Already up to date' ((-not (Test-Path "$d/.harness-backup")) -and ($o1.Out -cmatch 'Already up to date') -and ($o3.Out -cmatch 'Already up to date') -and ($o3.Out -cnotmatch 'kept') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'my edit'))
Age $d .claude/agents/reader.md 'old reader'; Put "$d/.claude/agents/reader.md" "my reader`n"; $o4 = Up $d
Check 'unchanged template: once the template does move, the edited file is kept and the incoming copy is saved' (($o4.Out -cmatch 'kept \.claude/agents/reader\.md') -and (Test-Path "$(BackupOf $d)/incoming/.claude/agents/reader.md") -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'my edit'))

# The kept-file wording, and the size of the difference for files that run or grant things
$d = NewDir; BaseInstall $d
Age $d .claude/hooks/plan-gate.sh 'old gate'; Put "$d/.claude/hooks/plan-gate.sh" "my gate`nline two`n"
Age $d .claude/settings.json 'old settings'; Put "$d/.claude/settings.json" "{`"mine`": true}`n"
Age $d .github/scripts/check-commit-size.sh 'old size'; Put "$d/.github/scripts/check-commit-size.sh" "my size`n"
Age $d .claude/agents/developer.md 'old developer'; Put "$d/.claude/agents/developer.md" "my developer`n"
$r = Up $d; $b = BackupOf $d
function NLines($p) { @([IO.File]::ReadAllLines($p)).Count }
$nh = 2 + (NLines "$TmplDir/.claude/hooks/plan-gate.sh"); $ns = 1 + (NLines "$TmplDir/.claude/settings.json"); $na = 1 + (NLines "$TmplDir/.claude/agents/developer.md")
Check 'kept: the line says differs from the recorded base, not that the owner changed it' ($r.Out.Contains('kept .claude/hooks/plan-gate.sh (differs from the recorded base)') -and ($r.Out -cnotmatch 'you changed'))
Check 'kept: a hook, settings.json and an agent also say how many lines differ' ($r.Out.Contains("kept .claude/hooks/plan-gate.sh (differs from the recorded base) ($nh lines differ), new version in ") -and $r.Out.Contains("kept .claude/settings.json (differs from the recorded base) ($ns lines differ)") -and $r.Out.Contains("kept .claude/agents/developer.md (differs from the recorded base) ($na lines differ)"))
Check 'kept: another file gets no line count' ($r.Out.Contains('kept .github/scripts/check-commit-size.sh (differs from the recorded base), new version in') -and (([regex]::Matches($r.Out, 'lines differ')).Count -eq 3))
Check 'kept: the closing note says they differ from the recorded base' (($r.Out -cmatch '(?m)^Kept because they differ from the recorded base') -and ($r.Out -cnotmatch 'Kept because you changed'))

# Upgrade writes are checked first: a parent folder that is a regular file stops it before any change
$d = NewDir; BaseInstall $d; Age $d .claude/agents/developer.md 'old developer'; Remove-Item "$d/docs" -Recurse -Force; Put "$d/docs" "i am a file`n"
$r = Up $d
Check 'apply: a parent folder that is a regular file stops the upgrade before any change' ($r.Threw -and ($r.Err -match 'docs is a file') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'old developer') -and -not (Test-Path "$d/.harness-backup"))

"$script:pass passed, $script:fail failed"
if ($script:fail -gt 0) { exit 1 }
