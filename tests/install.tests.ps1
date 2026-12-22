# Tests for install.ps1. Run: pwsh -File tests/install.tests.ps1
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$OnWin = $env:OS -eq 'Windows_NT'
$script:pass = 0; $script:fail = 0
function Check($name, [bool]$ok) { if ($ok) { $script:pass++; "ok   $name" } else { $script:fail++; "FAIL $name" } }
function SeedRng([int]$default) { $s = if ($env:PROP_SEED) { [int]$env:PROP_SEED } else { $default }; Write-Host "property seed: $s (PROP_SEED=$s replays it)"; New-Object System.Random $s }
function Skip($what) { "skip $what"; if (-not $OnWin) { $script:fail++; "FAIL skipped off Windows, where nothing may be skipped: $what" } }
function CopySecrets($d) { New-Item -ItemType Directory (Join-Path $d 'scripts') -Force | Out-Null; Copy-Item (Join-Path $Root 'scripts/secret-patterns.txt') (Join-Path $d 'scripts') }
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
Check 'copies deny.toml for Rust' (Test-Path "$d/deny.toml")
Check 'writes project name' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Name: My App')
Check 'writes purpose' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Purpose: A test app')
Check 'default stack is Rust' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Stack: Rust')

# 2. Node project: detects Node, skips Rust-only files
$d = NewDir; '{"name":"x"}' | Set-Content "$d/package.json"; Install $d
Check 'detects Node' ((Get-Content "$d/CLAUDE.md" -Raw) -match 'Stack: Node')
Check 'skips rust-toolchain for Node' (-not (Test-Path "$d/rust-toolchain.toml"))
Check 'skips deny.toml for Node' (-not (Test-Path "$d/deny.toml"))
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
function RunInstaller($inst, $a, $lines) { & $inst @a 6>&1 | ForEach-Object { $lines.Add("$_") } }
function InstallOut($d, $extra = @{}) {
  $a = @{ Target = $d; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = '' }
  foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }
  $lines = New-Object System.Collections.Generic.List[string]
  RunInstaller (Join-Path $Root 'install.ps1') $a $lines
  $lines -join "`n"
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
} else { Skip 'symlink checks (cannot create a symbolic link here)' }

# --- Commit at install (BC, 24/11/2026): on yes, only the files the installer wrote ---
$env:GIT_AUTHOR_NAME = 't'; $env:GIT_AUTHOR_EMAIL = 't@example.com'; $env:GIT_COMMITTER_NAME = 't'; $env:GIT_COMMITTER_EMAIL = 't@example.com'
function G($r, [string[]]$a) { $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'; try { & git -C $r @a 2>&1 } finally { $ErrorActionPreference = $old } }
function NewRepo { $r = NewDir; G $r @('init', '-q') | Out-Null; G $r @('config', 'commit.gpgsign', 'false') | Out-Null; 'base' | Set-Content "$r/base.txt"; G $r @('add', '-A') | Out-Null; G $r @('commit', '-qm', 'base') | Out-Null; $r }
function Head($r) { "$(G $r @('rev-parse', 'HEAD'))".Trim() }
function Staged($r) { @(G $r @('diff', '--cached', '--name-only') | ForEach-Object { "$_" }) }
function Clean($r) { ((Staged $r).Count -eq 0) -and (@(G $r @('status', '--porcelain', '--untracked-files=no')).Count -eq 0) }
function Count($r) { [int]("$(G $r @('rev-list', '--count', 'HEAD'))".Trim()) }
if (Get-Command git -ErrorAction SilentlyContinue) {
  $d = NewRepo; 'mine' | Set-Content "$d/notes.txt"; $base0 = "$(G $d @('rev-list', '--max-parents=0', 'HEAD'))".Trim()
  $out = InstallOut $d @{ CommitAnswer = '' }
  $tracked = "$(G $d @('ls-files'))"
  Check 'commits the installed files on Enter (yes)' (($tracked -match '\.claude/settings\.json') -and ($tracked -match 'CLAUDE\.md'))
  Check "does not commit the user's untracked file" (($tracked -notmatch 'notes\.txt') -and ("$(G $d @('status', '--porcelain'))" -match '\?\? notes\.txt'))
  Check 'the commit message says what it is' ("$(G $d @('log', '--format=%s'))" -match 'BC Guides harness')
  # The commit count may grow with the template, so check the boundaries and the numbering, not an exact count.
  # Idx: file path -> number of the commit (oldest first) that holds it. Rng: lowest and highest number among paths matching a regex.
  function Idx($r, $b) { $h = @{}; $i = 0; foreach ($c in @(G $r @('rev-list', '--reverse', "$b..HEAD"))) { $i++; foreach ($f in @(G $r @('show', '--name-only', '--format=', "$c"))) { if ("$f".Trim()) { $h["$f"] = $i } } }; $h }
  function Rng($h, $re) { $v = @($h.Keys | Where-Object { $_ -cmatch $re } | ForEach-Object { $h[$_] }); $m = $v | Measure-Object -Minimum -Maximum; @($m.Minimum, $m.Maximum) }
  $SKA = '^\.claude/skills/[abcdefghijklmnop]'; $SKB = '^\.claude/skills/[^abcdefghijklmnop]'
  $ix = Idx $d $base0; $nc = [int]("$(G $d @('rev-list', '--count', "$base0..HEAD"))".Trim())
  Check 'the last commit says part N of N, and N may grow with the template' (($nc -ge 5) -and ("$(G $d @('log', '--format=%s', '-1'))" -match "part $nc of $nc\)"))
  $a = Rng $ix '^(\.claude/agents/|\.github/)'; $sa = Rng $ix $SKA; $sb = Rng $ix $SKB; $hk = Rng $ix '^(\.claude/hooks/|\.claude/settings\.json)'; $rs = Rng $ix '^(CLAUDE\.md|docs/|rust-toolchain\.toml)'
  Check 'part 1 is the agents and .github, with no skills' (($a[0] -eq 1) -and ((Rng $ix '^\.claude/skills/')[0] -gt 1) -and ((Rng $ix '^\.github/')[0] -eq 1))
  Check 'the agents and .github come before skills a to p, which come before the other skills' (($a[1] -lt $sa[0]) -and ($sa[1] -lt $sb[0]))
  Check 'hooks and settings come after the skills and before the rest' (($sb[1] -lt $hk[0]) -and ($hk[1] -lt $rs[0]))
  Check 'says what it committed' ($out -cmatch 'Committed \d')

  # The template grows (BC, 24/11/2026): the installer adds commits instead of breaking the CI size check
  $g2 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g2; CopySecrets $g2; Copy-Item (Join-Path $Root 'template') (Join-Path $g2 'template') -Recurse
  1..300 | ForEach-Object { "line $_" } | Set-Content "$g2/template/.claude/skills/steward/big-a.md"
  1..350 | ForEach-Object { "line $_" } | Set-Content "$g2/template/docs/big-b.md"
  1..900 | ForEach-Object { "line $_" } | Set-Content "$g2/template/.claude/skills/security-audit/big-c.md"
  1..450 | ForEach-Object { "line $_" } | Set-Content "$g2/template/Cargo.lock"
  [IO.File]::WriteAllBytes("$g2/template/docs/blob.bin", (New-Object byte[] 3000))
  $d = NewRepo; $base = (Head $d)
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
  Check 'a grown template: more than five commits, numbered part N of M' (($n -gt 5) -and ("$(G $d @('log', '--format=%s', '-1'))" -match "part $n of $n\)"))
  Check 'a grown template: every file is committed, nothing left over' (("$(G $d @('status', '--porcelain'))".Trim() -eq '') -and ($out -cmatch 'Committed \d'))
  # Skill folders at the group boundary: p, a capitalised folder (Pz), q and a capitalised file directly under .claude/skills (same groups as install.sh)
  $g3 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g3; CopySecrets $g3; Copy-Item (Join-Path $Root 'template') (Join-Path $g3 'template') -Recurse
  foreach ($f in 'Pz/SKILL.md', 'q/SKILL.md', 'p/SKILL.md', 'Zloose.md') { $fp = "$g3/template/.claude/skills/$f"; New-Item -ItemType Directory -Force (Split-Path $fp) | Out-Null; 'x' | Set-Content $fp }
  $d3 = NewRepo; $b3 = (Head $d3)
  $a3 = @{ Target = $d3; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = ''; CommitAnswer = '' }
  $null = (& (Join-Path $g3 'install.ps1') @a3 6>&1 | Out-String)
  $i3 = Idx $d3 $b3; $sa3 = Rng $i3 $SKA; $sb3 = Rng $i3 $SKB
  $rp = Rng $i3 '^\.claude/skills/p/'; $rpz = Rng $i3 '^\.claude/skills/Pz/'; $rq = Rng $i3 '^\.claude/skills/q/'; $rz = Rng $i3 '^\.claude/skills/Zloose\.md'
  Check 'skills p is in the a to p group' (($null -ne $rp[1]) -and ($rp[1] -lt $sb3[0]))
  Check 'a capitalised skill folder (Pz) is in the other skills, not a to p' (($null -ne $rpz[0]) -and ($rpz[0] -gt $rp[1]))
  Check 'skills q is in the other skills' (($null -ne $rq[0]) -and ($rq[0] -gt $sa3[1]))
  Check 'a capitalised file directly under .claude/skills is in the other skills' (($null -ne $rz[0]) -and ($rz[0] -gt $sa3[1]))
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
  Check 'staged changes: no commit, staged file untouched' (((Count $d) -eq 1) -and (((Staged $d) -join "`n") -match 'staged\.txt') -and ($out -match 'staged'))
  $d = NewRepo; Install $d @{ Purpose = 'uses ghp_abcdefghijklmnopqrstuvwxyz0123456789AB'; CommitAnswer = '' }
  Check 'an answer that looks like a token stops the commit' ((Count $d) -eq 1)
  foreach ($variant in 'missing', 'empty', 'comments-only', 'invalid', 'directory') {
    $g = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g; Copy-Item (Join-Path $Root 'template') (Join-Path $g 'template') -Recurse; New-Item -ItemType Directory "$g/scripts" | Out-Null
    switch ($variant) {
      'empty' { New-Item -ItemType File "$g/scripts/secret-patterns.txt" | Out-Null }
      'comments-only' { Set-Content "$g/scripts/secret-patterns.txt" -Value "# nothing here`n" }
      'invalid' { Set-Content "$g/scripts/secret-patterns.txt" -Value 'ok(' }
      'directory' { New-Item -ItemType Directory "$g/scripts/secret-patterns.txt" | Out-Null }
    }
    $d = NewRepo
    $a = @{ Target = $d; Name = 'My App'; Purpose = 'A test app'; Stack = ''; TestCommand = ''; LintCommand = ''; Deploy = ''; CommitAnswer = '' }
    $out = (& (Join-Path $g 'install.ps1') @a 6>&1 | Out-String)
    Check "a $variant secret-pattern file stops the commit and says why" (((Count $d) -eq 1) -and (-not ((Staged $d) -join '')) -and ($out -match [regex]::Escape('secret patterns (scripts/secret-patterns.txt) cannot be read')))
  }
  $d = NewRepo
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`necho refused >&2`nexit 1" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  $cnt = Count $d; $stg = ((Staged $d) -join "`n").Trim()
  Check 'a refusing pre-commit hook: no commit, nothing staged, says so' (($cnt -eq 1) -and ($stg -eq '') -and ($out -match 'Could not commit') -and ($out -cnotmatch 'Committed \d'))
  if (($cnt -ne 1) -or ($stg -ne '') -or ($out -notmatch 'Could not commit') -or ($out -cmatch 'Committed \d')) { Write-Host "DIAG count=$cnt staged=[$stg] output=[$out]" }
  Check 'the installed files stay after a refused commit' ((Test-Path "$d/.claude/settings.json") -and (Test-Path "$d/CLAUDE.md"))
  $d = NewRepo
  Set-Content "$d/.git/hooks/post-commit" -Value "#!/bin/sh`ngit reset -q --soft HEAD~1" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/post-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'a commit undone by a hook is detected and not called a success' (($out -match 'no longer there') -and ($out -cnotmatch 'Committed \d'))
  Check 'the undone commit leaves nothing staged' ((Staged $d).Count -eq 0)

  # A hook that refuses the hooks commit: the commits before it stay committed and the message says so
  $d = NewRepo
  Set-Content "$d/.git/hooks/pre-commit" -Value "#!/bin/sh`nif git diff --cached --name-only | grep -q '^.claude/hooks/'; then echo 'no hooks please' >&2; exit 1; fi" -NoNewline
  if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) { & chmod +x "$d/.git/hooks/pre-commit" }
  $out = InstallOut $d @{ CommitAnswer = '' }
  Check 'a refusal on the hooks commit says the earlier commits are committed and shows the reason' (($out -match '\d+ of \d+ commits') -and ($out -match 'no hooks please') -and ("$(G $d @('ls-files'))" -notmatch '\.claude/hooks/') -and ("$(G $d @('ls-files'))" -match '\.claude/agents/') -and ("$(G $d @('ls-files'))" -match '\.claude/skills/steward/') -and ((Staged $d).Count -eq 0))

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
} else { Skip 'commit checks (git not found)' }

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
$nrep = @(RelFiles $TmplDir | Where-Object { $_ -cmatch '^(\.claude/|\.github/scripts/|\.github/workflows/(ci|check)\.yml$)' }).Count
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
$g3 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g3; CopySecrets $g3; Copy-Item $TmplDir (Join-Path $g3 'template') -Recurse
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
function Up($d, $extra = @{}, $cc = $null, $inst = $null) {
  if (-not $inst) { $inst = Join-Path $Root 'install.ps1' }
  $a = @{ Target = $d; Upgrade = $true }
  foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }
  $lines = New-Object System.Collections.Generic.List[string]; $err = ''
  $old = $env:CLAUDECODE; $env:CLAUDECODE = $cc
  try { RunInstaller $inst $a $lines } catch { $err = $_.Exception.Message } finally { $env:CLAUDECODE = $old }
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
function NoStack($d, $pkg = '{}') { Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^- Stack: [^\r\n]*\r?\n', ''); Put "$d/package.json" $pkg }
function Removed([int]$n) { ($n -le 0x1F) -or (($n -ge 0x7F) -and ($n -le 0x9F)) -or (($n -ge 0x202A) -and ($n -le 0x202E)) -or (($n -ge 0x2066) -and ($n -le 0x2069)) }
$CiKept = 'kept \.github/workflows/ci\.yml \(Rust only, but you changed it\)'
$CiLink = 'kept \.github/workflows/ci\.yml \(Rust only, but it is a symbolic link\)'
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
Check 'upgrade does not add a missing replace-set file when there is no base (it may be a deletion)' ((-not (Test-Path "$d/.claude/agents/judge.md")) -and ($r.Out -cnotmatch '(?m)^  added \.claude/agents/judge\.md$') -and ($r.Out -cmatch '(?m)^  not added \.claude/agents/judge\.md '))
Check 'upgrade says what it replaced and the summary' ((-not $r.Threw) -and ($r.Out -cmatch '(?m)^  replaced \.claude/agents/developer\.md$') -and ($r.Out -cmatch '(?m)^Upgrade: 1 replaced, 0 added, 1 not added \(missing\), \d+ unchanged\.$'))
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
} else { Skip 'upgrade symlink checks (cannot create a symbolic link here)' }

$d = NewDir; '{"name":"x"}' | Set-Content "$d/package.json"; BaseInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"; Remove-Item "$d/$BaseDir" -Recurse -Force
$r = Up $d
Check 'Node stack: the agents are upgraded but ci.yml and rust-toolchain are not created' (((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and -not (Test-Path "$d/.github/workflows/ci.yml") -and -not (Test-Path "$d/rust-toolchain.toml"))
New-Item -ItemType Directory "$d/.github/workflows" -Force | Out-Null; Put "$d/.github/workflows/ci.yml" "my ci`n"; $r = Up $d
Check 'Node stack: an existing ci.yml is not touched' ((-not $r.Threw) -and ((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'my ci'))
$d = NewDir; OldInstall $d; Put "$d/.github/workflows/ci.yml" "old ci`n"; Put "$d/.github/scripts/check-commit-size.sh" "old script`n"; Up $d | Out-Null
Check 'Rust stack: ci.yml and the CI scripts are replaced' (((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml")) -and ((Sha "$TmplDir/.github/scripts/check-commit-size.sh") -ceq (Sha "$d/.github/scripts/check-commit-size.sh")))

$HANDLE = 'Reminder: .github/CODEOWNERS still holds the placeholder @your-github-handle, so those lines name nobody. Replace it with your own GitHub handle or a team.'
function Reminders($out) { @($out -split "`r?`n" | Where-Object { $_ -ceq $HANDLE }).Count }
$d = NewDir; $o = InstallOut $d @{ NoCommit = $true }; $ol = @($o -split "`r?`n")
Check 'codeowners: a fresh install prints the reminder once, before the Done line' (((Reminders $o) -eq 1) -and ([Array]::IndexOf($ol, $HANDLE) -lt [Array]::FindIndex([string[]]$ol, [Predicate[string]] { param($l) $l.StartsWith('Done') })))
Check 'codeowners: an upgrade prints it once too' ((Reminders (Up $d).Out) -eq 1)
$co = "$d/.github/CODEOWNERS"; Put $co ((Txt $co) -replace '(?m)^([^#\r\n]*)@your-github-handle', '$1@me')
Check 'codeowners: no reminder once every rule line is replaced, though the header comment still names it' (((Txt $co) -cmatch '(?m)^#.*@your-github-handle') -and ((Reminders (Up $d).Out) -eq 0) -and ((Reminders (InstallOut $d @{ NoCommit = $true })) -eq 0))
if ($canLink) {
  Remove-Item $co; Put "$d/placeholder" "x @your-github-handle`n"; New-Item -ItemType SymbolicLink -Path $co -Target "$d/placeholder" | Out-Null
  Check 'codeowners: a symbolic link is not read, so no reminder' ((Reminders (Up $d).Out) -eq 0)
} else { Skip 'codeowners symlink check (cannot create a symbolic link here)' }

# --- Upgrade reads the stack from the Project section, and falls back to file detection only without it ---
$d = NewDir; Install $d @{ Stack = 'Python'; NoCommit = $true }; Remove-Item "$d/$BaseDir" -Recurse -Force
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^## Project\r?$', "## Project`n```````n- Stack: Node`n``````")
New-Item -ItemType Directory "$d/.github/workflows" -Force | Out-Null; Put "$d/.github/workflows/ci.yml" "old ci`n"; Put "$d/.claude/agents/developer.md" "stale`n"
$r = Up $d
Check 'stack: a recorded Python stack keeps ci.yml, and a fenced Stack line is ignored' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and ($r.Out -cmatch $CiKept))
$d = NewDir; OldInstall $d; Put "$d/package.json" '{"name":"x"}'; Put "$d/.github/workflows/ci.yml" "old ci`n"; Up $d | Out-Null
Check 'stack: a recorded Rust stack wins over a package.json at the root' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; OldInstall $d; NoStack $d '{"name":"x"}'; Put "$d/.github/workflows/ci.yml" "old ci`n"; $r = Up $d
Check 'stack: with no Stack line it falls back to detection (Node, so ci.yml is kept)' ((-not $r.Threw) -and ((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci'))
$d = NewDir; Install $d @{ Stack = 'Rust + TypeScript (Workers)'; NoCommit = $true }
Check 'stack: a Rust + TypeScript install records ci.yml in the manifest' ((Txt "$d/$BaseDir/manifest.sha256") -match '  \.github/workflows/ci\.yml')
Age $d .github/workflows/ci.yml 'old ci'; $r = Up $d
Check "stack: 'Rust + TypeScript (Workers)' upgrades ci.yml" (((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml")) -and ($r.Out -cnotmatch 'Rust only'))
$d = NewDir; OldInstall $d; SetStack $d 'Go'; Put "$d/.github/workflows/ci.yml" "old ci`n"; $r = Up $d
Check 'stack: a Go stack with no base and a ci.yml that is not Rust leaves ci.yml alone' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ($r.Out -cmatch $CiKept))
$d = NewDir; BaseInstall $d; NoStack $d; Age $d .github/workflows/ci.yml 'old ci'; Up $d | Out-Null
Check 'stack: with no Stack line, ci.yml in the manifest means it is upgraded' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; OldInstall $d; NoStack $d; Put "$d/.github/workflows/ci.yml" "run: cargo test`n"; Up $d | Out-Null
Check 'stack: with no Stack line, a ci.yml that runs cargo is the Rust one, so it is upgraded' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; BaseInstall $d; Age $d .github/workflows/check.yml 'old check'; Up $d | Out-Null
Check 'check.yml: an upgrade replaces an unedited copy' (((Sha "$TmplDir/.github/workflows/check.yml") -ceq (Sha "$d/.github/workflows/check.yml")) -and ((Txt "$d/$BaseDir/manifest.sha256") -match '  \.github/workflows/check\.yml'))
$d = NewDir; BaseInstall $d; Age $d .github/workflows/check.yml 'old check'; Put "$d/.github/workflows/check.yml" "my check`n"; $r = Up $d; $b = BackupOf $d
Check 'check.yml: an upgrade keeps an edited copy and saves the new one in incoming' (((Txt "$d/.github/workflows/check.yml").Trim() -ceq 'my check') -and ((Sha "$TmplDir/.github/workflows/check.yml") -ceq (Sha "$b/incoming/.github/workflows/check.yml")) -and ($r.Out -cmatch 'kept \.github/workflows/check\.yml'))
$d = NewDir; BaseInstall $d; SetStack $d 'Go'; Age $d .github/workflows/check.yml 'old check'; Up $d | Out-Null
Check 'check.yml: a Go stack still gets the new copy, it is not Rust only' ((Sha "$TmplDir/.github/workflows/check.yml") -ceq (Sha "$d/.github/workflows/check.yml"))
$d = NewDir; BaseInstall $d; SetStack $d 'Go'; Age $d .github/workflows/ci.yml 'old ci'; Put "$d/.github/workflows/ci.yml" "my ci`n"; Put "$d/deny.toml" "my deny`n"; $r = Up $d
Check 'rust-only: a Go stack whose base records ci.yml is not Rust, so the changed ci.yml is kept and named' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'my ci') -and ($r.Out -cmatch $CiKept))
Check 'rust-only: a changed deny.toml is kept, named and untouched' (((Txt "$d/deny.toml").Trim() -ceq 'my deny') -and ($r.Out -cmatch 'kept deny\.toml \(Rust only, but you changed it\)'))
$d = NewDir; OldInstall $d; SetStack $d 'Go'; Put "$d/.github/workflows/ci.yml" "run: cargo test`n"; Up $d | Out-Null
Check 'rust-only: a Go stack beats a ci.yml that runs cargo' ((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'run: cargo test')
if ($canLink) {
  $d = NewDir; BaseInstall $d; SetStack $d 'Go'; Remove-Item "$d/.github/workflows/ci.yml"; New-Item -ItemType SymbolicLink -Path "$d/.github/workflows/ci.yml" -Target "$d/deny.toml" | Out-Null; $r = Up $d
  Check 'rust-only: a link at ci.yml is kept and reported' ((IsLinkT "$d/.github/workflows/ci.yml") -and ($r.Out -cmatch $CiLink))
  $d = NewDir; BaseInstall $d; SetStack $d 'Go'; Move-Item "$d/.github/workflows" "$d/wf-real"; New-Item -ItemType SymbolicLink -Path "$d/.github/workflows" -Target "$d/wf-real" | Out-Null; $r = Up $d
  Check 'rust-only: a symlinked parent folder keeps ci.yml as a link, never read through' ((IsLinkT "$d/.github/workflows") -and ($r.Out -cmatch $CiLink))
} else { Skip 'rust-only link checks (cannot create a symbolic link here)' }
$d = NewDir; OldInstall $d; NoStack $d; Put "$d/.github/workflows/ci.yml" "old ci`n"; Put "$d/deny.toml" "my deny`n"; $r = Up $d
Check 'rust-only: with no Stack line there is no classification and no offer' (($r.Out -cmatch 'skipped deny\.toml \(Rust only\)') -and ($r.Out -cnotmatch 'kept [^\n]*Rust only') -and ((Txt "$d/deny.toml").Trim() -ceq 'my deny'))
if (Get-Command git -ErrorAction SilentlyContinue) {
  $d = NewDir; BaseInstall $d; SetStack $d 'Go'; Put "$d/rust-toolchain.toml" "old`n"
  G $d @('init', '-q') | Out-Null; G $d @('config', 'commit.gpgsign', 'false') | Out-Null; G $d @('add', '-A') | Out-Null; G $d @('commit', '-qm', 'base') | Out-Null
  Copy-Item "$TmplDir/rust-toolchain.toml" "$d/rust-toolchain.toml" -Force; $r = Up $d @{ NoCommit = $true }
  Check 'rust-only: a tracked unchanged file with uncommitted changes is kept, named, and the upgrade finishes' (($r.Out -cmatch 'kept rust-toolchain\.toml \(Rust only, uncommitted changes\)') -and ($r.Out -cmatch 'Upgrade:|Already up to date'))
  $fb = NewDir; $realGit = (Get-Command git -CommandType Application | Select-Object -First 1).Source
  if ($OnWin) { Put "$fb/git.cmd" "@echo off`r`n:next`r`nif `"%~1`"==`"`" goto run`r`nif /i `"%~1`"==`"status`" exit /b 1`r`nshift`r`ngoto next`r`n:run`r`n`"%REAL_GIT%`" %*`r`n" }
  else { Put "$fb/git" "#!/bin/sh`nfor a in `"`$@`"; do [ `"`$a`" != status ] || exit 1; done`nexec `"`$REAL_GIT`" `"`$@`"`n"; chmod +x "$fb/git" }
  G $d @('commit', '-qm', 'clean', '--', 'rust-toolchain.toml') | Out-Null; $r = Up $d @{ NoCommit = $true }
  $nm = 'rust-only: with a clean tree and a working git the unchanged file is skipped, not kept'
  if ($OnWin) {
    Check 'windows: with a clean tree and a working git the unchanged file is kept with the Windows reason' ($r.Out -cmatch 'kept rust-toolchain\.toml \(Rust only, not removed on Windows\)')
    Skip "$nm (Windows keeps it instead)"
  } else { Check $nm ($r.Out -cmatch 'skipped rust-toolchain\.toml \(Rust only\)') }
  $oldPath = $env:PATH; $env:PATH = "$fb$([IO.Path]::PathSeparator)$oldPath"; $env:REAL_GIT = $realGit
  try { $r = Up $d @{ NoCommit = $true } } finally { $env:PATH = $oldPath; $env:REAL_GIT = $null }
  Check 'rust-only: a git status failure keeps an unchanged file as uncommitted' ($r.Out -cmatch 'kept rust-toolchain\.toml \(Rust only, uncommitted changes\)')
} else { Skip 'rust-only git checks (git not found)' }
$d = NewDir; OldInstall $d; SetStack $d 'Trustless Go'; Put "$d/.github/workflows/ci.yml" "old ci`n"; $r = Up $d
Check 'stack: a word that merely contains rust (Trustless) is not Rust' (((Txt "$d/.github/workflows/ci.yml").Trim() -ceq 'old ci') -and ($r.Out -cmatch $CiKept))
$d = NewDir; OldInstall $d; SetStack $d 'rust/Workers'; Put "$d/.github/workflows/ci.yml" "old ci`n"; Up $d | Out-Null
Check 'stack: rust as a word (lower case, next to a slash) is Rust' ((Sha "$TmplDir/.github/workflows/ci.yml") -ceq (Sha "$d/.github/workflows/ci.yml"))
$d = NewDir; BaseInstall $d; SetStack $d ('Go' + [char]27 + '[31mred'); $r = Up $d
Check 'stack: a control character in the recorded Stack line is not printed' (($r.Out -cmatch 'Stack: Go') -and -not $r.Out.Contains([string][char]27))

$d = NewDir; BaseInstall $d; SetStack $d ([string][char]1 + [char]2 + [char]27); Put "$d/deny.toml" "my deny`n"; $r = Up $d
Check 'rust-only: a Stack line made only of control characters counts as no Stack line' (($r.Out -cnotmatch 'from the Project section') -and ($r.Out -cnotmatch 'kept [^\n]*Rust only') -and ((Txt "$d/deny.toml").Trim() -ceq 'my deny'))
$rngS = SeedRng 20260217; $rmChars = @(0..0x2069 | Where-Object { (Removed $_) -and ($_ -ne 10) -and ($_ -ne 13) }); $bad = 0
for ($n = 0; $n -lt 8; $n++) {
  $v = -join (1..($rngS.Next(1, 7)) | ForEach-Object { [char]$rmChars[$rngS.Next($rmChars.Count)] })
  $d = NewDir; BaseInstall $d; SetStack $d $v; Put "$d/deny.toml" "my deny`n"; $r = Up $d
  if (($r.Out -cmatch 'from the Project section') -or ($r.Out -cmatch 'kept [^\n]*Rust only') -or ((Txt "$d/deny.toml").Trim() -cne 'my deny')) { $bad++ }
}
Check 'stack: property: a Stack value made only of removed characters never sets a recorded stack (8 seeded cases)' ($bad -eq 0)
$d = NewDir; BaseInstall $d; SetStack $d 'Go'
$oldCc = $env:CLAUDECODE; $env:CLAUDECODE = $null
try { $ni = ($null | & (Get-Process -Id $PID).Path -NonInteractive -NoProfile -File (Join-Path $Root 'install.ps1') -Target $d -Upgrade -NoCommit 2>&1 | Out-String); $niRc = $LASTEXITCODE } finally { $env:CLAUDECODE = $oldCc }
$niWhy = if ($OnWin) { 'Rust only, not removed on Windows' } else { 'you answered no' }
$niFiles = @('rust-toolchain.toml', 'deny.toml', '.github/workflows/ci.yml'); $niKept = $niFiles | Where-Object { $ni.Contains("kept $_ ($niWhy)") }
Check 'noninteractive: with stdin piped, so Read-Answer takes its redirected-input branch and not the Read-Host throw, an upgrade in a -NonInteractive host with no -RemoveAnswer exits 0, names and keeps all three Rust-only files and removes nothing' (($niRc -eq 0) -and (@($niKept).Count -eq 3) -and (@($niFiles | Where-Object { Test-Path -LiteralPath "$d/$_" }).Count -eq 3) -and ($ni -cnotmatch '(?m)^\s*removed ') -and -not (Test-Path "$d/.harness-backup"))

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
Check 'no base: differing files are replaced as before, with the warning, and a missing file is not added back' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/security-reviewer.md") -ceq (Sha "$d/.claude/agents/security-reviewer.md")) -and ((Txt "$b/.claude/agents/security-reviewer.md").Trim() -ceq 'my edit') -and (-not (Test-Path "$d/.claude/agents/judge.md")) -and ($r.Out -cmatch 'your copy is in') -and ($r.Out -cnotmatch 'kept \.claude'))
Check 'no base: the missing file is recorded in the base, so the next upgrade leaves it out' ((Txt "$d/$BaseDir/manifest.sha256").Contains((Sha "$TmplDir/.claude/agents/judge.md") + '  .claude/agents/judge.md'))
$r2 = Up $d
Check 'no base: a second upgrade still does not add the file back' ((-not $r2.Threw) -and (-not (Test-Path "$d/.claude/agents/judge.md")) -and ($r2.Out -cmatch 'left out \.claude/agents/judge\.md'))
$d = NewDir; OldInstall $d; Remove-Item "$d/.claude/skills/plan-approval/check-owners.sh"; Remove-Item "$d/.claude/agents/judge.md"; $r = Up $d; $b = BackupOf $d
Check 'no base: a missing file the pre-base template never had is new, so it is added' (((Sha "$TmplDir/.claude/skills/plan-approval/check-owners.sh") -ceq (Sha "$d/.claude/skills/plan-approval/check-owners.sh")) -and ($r.Out -cmatch '(?m)^  added \.claude/skills/plan-approval/check-owners\.sh$') -and ($r.Out -cnotmatch 'not added \.claude/skills/plan-approval/check-owners\.sh'))
Check "no base: the template copy of a file not added goes to the backup's incoming folder, and the message names it" (((Sha "$TmplDir/.claude/agents/judge.md") -ceq (Sha "$b/incoming/.claude/agents/judge.md")) -and $r.Out.Contains('incoming/.claude/agents/judge.md if you want it'))
Check 'no base: the first upgrade creates the base from the new template files' (((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/$BaseDir/CLAUDE.md")) -and ((Txt "$d/$BaseDir/manifest.sha256").Contains((Sha "$TmplDir/.claude/agents/developer.md") + '  .claude/agents/developer.md')) -and (@([IO.File]::ReadAllLines("$d/$BaseDir/manifest.sha256")).Count -eq $nrep))
$d = NewDir; OldInstall $d; $r = Up $d
Check 'no base and nothing to replace: the base is still created, and it is said' ((Test-Path "$d/$BaseDir/manifest.sha256") -and ($r.Out -cmatch 'wrote \.claude/harness-base/manifest\.sha256'))
$d = NewDir; OldInstall $d; Put "$d/.claude/agents/developer.md" "stale`n"; $r = Up $d
Check 'base: the base folder is not counted as the owner files' ((-not $r.Threw) -and ($r.Out -cnotmatch '(?m)^Note:'))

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

# --- Upgrade: CLAUDE.md is merged line by line against the base, never replaced ---
$PROP = '- Write property tests for pure logic'
function Rx($t) { [regex]::Escape($t) }
function DelLines($p, $re) { Put $p ((((Txt $p) -split "`n") | Where-Object { $_ -cnotmatch $re }) -join "`n") }
function Both($d, $re) { DelLines "$d/CLAUDE.md" $re; DelLines "$d/$BaseDir/CLAUDE.md" $re }  # the template moved on: the owner (never edited) and the base both lack the line
function Subseq($orig, $new) { $o = @($orig -split "`n"); $i = 0; foreach ($x in @($new -split "`n")) { if (($i -lt $o.Count) -and ($x -ceq $o[$i])) { $i++ } }; $i -eq $o.Count }
function LineIdx($text, $re) { $a = @($text -split "`n"); for ($i = 0; $i -lt $a.Count; $i++) { if ($a[$i] -cmatch $re) { return $i } }; -1 }
function Cnt($text, $re) { ([regex]::Matches($text, $re, 'Multiline')).Count }
function TmplCopy($edit) { $g = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g; CopySecrets $g; Copy-Item $TmplDir (Join-Path $g 'template') -Recurse; Put "$g/template/CLAUDE.md" (& $edit (Txt "$g/template/CLAUDE.md")); $g }
function UpG($g, $d) { Up $d @{} $null (Join-Path $g 'install.ps1') }
$d = NewDir; BaseInstall $d
Both $d "^$PROP"
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?ms)^## Review loop[^\n]*\n.*?(?=^## Project)', '')
Put "$d/$BaseDir/CLAUDE.md" ((Txt "$d/$BaseDir/CLAUDE.md") -replace '(?ms)^## Review loop.*\z', '')
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^(- Never log tokens[^\r\n]*)', '$1   ' -replace '(?m)^(- Commits of 400 lines[^\r\n]*)', "`$1`n- my own rule about naming")
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") + "`n## My notes`nkeep me`n`n```````n## Review loop`n```````n")
$orig = Txt "$d/CLAUDE.md"; Put "$d/claude.orig" $orig
$r = Up $d; $b = BackupOf $d; $new = Txt "$d/CLAUDE.md"
Check "merge: the owner's Project section and own lines are kept" ((-not $r.Threw) -and ($new -match 'Name: My App') -and ($new -cmatch '(?m)^- my own rule about naming\r?$') -and ($new -cmatch '(?m)^keep me\r?$') -and ((Cnt $new '^## Project\r?$') -eq 1))
Check 'merge: a missing rule line comes back at the end of its section' (($new -cmatch ('(?m)^' + (Rx $PROP))) -and ((LineIdx $new ('^' + (Rx $PROP))) -eq ((LineIdx $new '^## Never') - 2)))
$lastLine = @($new -split "`n" | Where-Object { $_.Trim() })[-1]
Check 'merge: a missing section is appended whole, even when a fenced heading looks like it' (($new -cmatch '(?m)^- Any failed check goes back to the developer\.') -and ((Cnt $new '^## Review loop\r?$') -eq 2) -and ($lastLine -match 'After three review turns'))
Check 'merge: a line that differs only in trailing space is not added again' ((Cnt $new '^- Never log tokens') -eq 1)
Check 'merge: every owner line is still there, in order' (Subseq $orig $new)
Check 'merge: tells the user which lines it added' (($r.Out -cmatch ('(?m)^  added to CLAUDE\.md: ' + (Rx $PROP))) -and ($r.Out -cmatch '(?m)^  added to CLAUDE\.md: ## Review loop'))
Check 'merge: the original CLAUDE.md is in the backup' ((Sha "$d/claude.orig") -ceq (Sha "$b/CLAUDE.md"))
Check 'merge: never writes CLAUDE.harness.md' (-not (Test-Path "$d/CLAUDE.harness.md"))
$r2 = Up $d
Check 'merge: a second upgrade adds nothing and makes no new backup' (($r2.Out -cmatch 'Already up to date') -and (@(Get-ChildItem "$d/.harness-backup" -Directory).Count -eq 1))
$d = NewDir; BaseInstall $d
$oldAgents = "## Agents (see .claude/agents)`n- ``developer`` writes all code, test first.`n"
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?ms)^## Review loop[^\n]*\n.*?(?=^## Project)', ($oldAgents + "`n"))
Put "$d/$BaseDir/CLAUDE.md" (((Txt "$d/$BaseDir/CLAUDE.md") -replace '(?ms)^## Review loop.*\z', '') + $oldAgents)
$orig = Txt "$d/CLAUDE.md"; Up $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'merge: dropping the Agents section and adding the Review loop keeps every owner Never rule' ((Subseq $orig $new) -and ($new -cmatch '(?m)^- Never commit secrets') -and ($new -cmatch '(?m)^- Never log tokens') -and ($new -cmatch '(?m)^- Never post to a real external account') -and ($new -cmatch '(?m)^- Never add a dependency'))
$OldBase = Txt (Join-Path $Root 'tests/fixtures/claude-md-old-base.md'); $FailedChk = '- Any failed check goes back to the developer.'
$d = NewDir; BaseInstall $d; $proj = [regex]::Match((Txt "$d/CLAUDE.md"), '(?ms)^## Project.*\z').Value
Put "$d/CLAUDE.md" ($OldBase + "- my own agents rule`n`n" + $proj); Put "$d/$BaseDir/CLAUDE.md" $OldBase; $orig = Txt "$d/CLAUDE.md"
$r = Up $d; $new = Txt "$d/CLAUDE.md"; $r2 = Up $d
Check 'old base: every owner line is kept, in order, including the whole old Agents section and the owner line in it' ((-not $r.Threw) -and (Subseq $orig $new) -and ($new -cmatch '(?m)^## Agents \(see \.claude/agents\)') -and ($new -cmatch '(?m)^- my own agents rule'))
Check 'old base: the new Review loop section is added once, and the old failed-check line stays in Agents until the owner deletes it' (((Cnt $new '^## Review loop\r?$') -eq 1) -and ((Cnt $new ('^' + (Rx $FailedChk))) -eq 2) -and ($r.Out -cmatch '(?m)^  added to CLAUDE\.md: ## Review loop\r?$'))
Check 'old base: the note says your own lines are kept, and the base moves on so a second upgrade is quiet' (($r.Out -cmatch '(?m)^CLAUDE\.md: your own lines are kept\.') -and ((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/$BaseDir/CLAUDE.md")) -and ($r2.Out -cmatch 'Already up to date'))
Check "old base: no 'the template no longer has' note is printed for a line of the dropped Agents section" ($r.Out -cnotmatch 'the template no longer has')
$d = NewDir; BaseInstall $d; Both $d "^$PROP"; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace "`r?`n", "`r`n"); $orig = Txt "$d/CLAUDE.md"
Up $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'merge: CRLF: every owner line is still there, in order, and the line is restored' ((Subseq $orig $new) -and ($new -cmatch ('(?m)^' + (Rx $PROP))))
Check 'merge: a CRLF CLAUDE.md stays CRLF' ($new -cnotmatch '(?<!\r)\n')
$g = TmplCopy { param($t) $t -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n- " + ('x' * 150)) }
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; $r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'merge: a long added line is added and every owner line is still there, in order' (($new -cmatch '(?m)^- x{150}\r?$') -and (Subseq $orig $new))
Check 'merge: a long added line is cut at 100 characters in the output' (@($r.Out -split "`n" | Where-Object { $_ -cmatch '^  added to CLAUDE\.md: - xxx' -and $_.Length -lt 140 }).Count -eq 1)

# Three-way: the owner's reworded and deleted lines stay as they are
$GRAM = '- Logic lives in `crates/domain`. The Worker and API only validate and map.'
$d = NewDir; BaseInstall $d
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^- Logic lives in the domain crate[^\r\n]*', $GRAM.Replace('$', '$$'))
DelLines "$d/CLAUDE.md" '^- Never post to a real external account'
Both $d "^$PROP"
foreach ($f in @("$d/CLAUDE.md", "$d/$BaseDir/CLAUDE.md")) { Put $f ((Txt $f) -replace '(?m)^(- Show proof at each step[^\r\n]*)', "`$1`n- an old rule only the old template had") }
$orig = Txt "$d/CLAUDE.md"; $r = Up $d; $new = Txt "$d/CLAUDE.md"
Check 'three-way: every owner line is still there, in order' (Subseq $orig $new)
Check 'three-way: a line the owner reworded is not added again, and the new template line is' (((Cnt $new 'Logic lives') -eq 1) -and $new.Contains($GRAM) -and ($new -cmatch ('(?m)^' + (Rx $PROP))) -and ((Cnt $r.Out '^  added to CLAUDE\.md:') -eq 1))
Check 'three-way: a template line the owner deleted is not put back' ($new -notmatch 'Never post to a real external account')
Check "three-way: a line removed from the template is not removed from the owner's file" ($new -match 'an old rule only the old template had')
Check 'three-way: the base is now the new template, so the next upgrade is quiet' (((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/$BaseDir/CLAUDE.md")) -and ((Up $d).Out -cmatch 'Already up to date'))
$d = NewDir; BaseInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^## Never \(rules[^\r\n]*', '## Never do'); $orig = Txt "$d/CLAUDE.md"
$r = Up $d; $new = Txt "$d/CLAUDE.md"
Check 'three-way: renamed section: every owner line is still there, in order' (Subseq $orig $new)
Check 'three-way: a renamed section is appended whole and the user is told' (($new -cmatch '(?m)^## Never \(rules, because') -and ($new -cmatch '(?m)^## Never do\r?$') -and ($r.Out -cmatch '(?m)^  note: .*## Never \(rules, because.*not in your CLAUDE\.md'))
$PAR = '- Linter on every edit'; $CARGO = '^  `cargo fmt --all --check`'
$d = NewDir; BaseInstall $d; Both $d $CARGO; $orig = Txt "$d/CLAUDE.md"; Up $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'three-way: a new indented line goes right after its unchanged parent, owner lines kept in order' ((Subseq $orig $new) -and ((LineIdx $new $CARGO) -eq ((LineIdx $new ('^' + (Rx $PAR))) + 1)))
$d = NewDir; BaseInstall $d; Both $d ('^(' + (Rx $PAR) + '|  `cargo fmt)'); $orig = Txt "$d/CLAUDE.md"; Up $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'three-way: a new parent line and its indented line are added together, in order' ((Subseq $orig $new) -and ((LineIdx $new $CARGO) -eq ((LineIdx $new ('^' + (Rx $PAR))) + 1)))
$d = NewDir; BaseInstall $d; Both $d $CARGO; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^- Linter on every edit', '- Lint on every edit'); $orig = Txt "$d/CLAUDE.md"; Up $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'three-way: an indented line whose parent the owner reworded goes at the section end' ((Subseq $orig $new) -and ((Cnt $new 'cargo fmt --all --check') -eq 1) -and ((LineIdx $new 'cargo fmt --all --check') -eq ((LineIdx $new '^## Never') - 2)))

# A line the template reworded
$OLDC = '- Commits of 400 lines or fewer. Methods under 100 lines.'; $NEWC = '- Commits of 300 lines or fewer. Methods under 80 lines.'
$g = TmplCopy { param($t) $t -replace ('(?m)^' + (Rx $OLDC)), $NEWC }
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; $n0 = LineIdx $orig ('^' + (Rx $OLDC)); $rest = ((($orig -split "`n") | Where-Object { $_ -cnotmatch ('^' + (Rx $OLDC)) }) -join "`n")
$r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: an unchanged line is replaced in place, not duplicated' ((-not $r.Threw) -and ((LineIdx $new ('^' + (Rx $NEWC))) -eq $n0) -and -not $new.Contains($OLDC) -and ((Cnt $new (Rx $NEWC)) -eq 1))
Check 'reword: every other owner line is still there, in order, and the replacement is reported' ((Subseq $rest $new) -and $r.Out.Contains('note: reworded in the template, replaced your unchanged line') -and ($r.Out -notmatch 'no longer has'))
Check 'reword: the base moved on, so the next upgrade is quiet' (((UpG $g $d).Out -cmatch 'Already up to date') -and ((Cnt (Txt "$d/CLAUDE.md") (Rx $NEWC)) -eq 1))
$d = NewDir; BaseInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace "`r?`n", "`r`n"); UpG $g $d | Out-Null; $new = Txt "$d/CLAUDE.md"
Check 'reword: a CRLF CLAUDE.md stays CRLF with the line replaced' ($new.Contains($NEWC) -and ($new -cnotmatch '(?<!\r)\n') -and -not $new.Contains($OLDC))
$d = NewDir; BaseInstall $d; $EDC = '- Commits of 250 lines or fewer. Methods under 100 lines.'; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace ('(?m)^' + (Rx $OLDC)), $EDC); $orig = Txt "$d/CLAUDE.md"
$r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: a line the owner edited is kept, the new line is added once, and the note says so' ((Subseq $orig $new) -and ($new -cmatch ('(?m)^' + (Rx $EDC))) -and ((Cnt $new ('^' + (Rx $NEWC))) -eq 1) -and $r.Out.Contains("the template no longer has: $OLDC (you still have it)"))
$d = NewDir; BaseInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace ('(?m)^' + (Rx $OLDC)), ($OLDC + '  ')); $n0 = LineIdx (Txt "$d/CLAUDE.md") (Rx $OLDC)
$r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: an owner line with trailing spaces is replaced in place by the reworded line, nothing duplicated, note printed' (((LineIdx $new ('^' + (Rx $NEWC))) -eq $n0) -and -not $new.Contains($OLDC) -and ((Cnt $new (Rx $NEWC)) -eq 1) -and $r.Out.Contains('replaced your unchanged line'))
$g2 = TmplCopy { param($t) $t -replace ('(?m)^' + (Rx $OLDC)), ($NEWC + "`n- a second new line") }
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; $r = UpG $g2 $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: one line gone and two new has no safe pairing: the owner line stays, both new lines are added, note printed' ((Subseq $orig $new) -and ($new -cmatch ('(?m)^' + (Rx $OLDC))) -and ($new -cmatch ('(?m)^' + (Rx $NEWC))) -and ($new -cmatch '(?m)^- a second new line') -and $r.Out.Contains("the template no longer has: $OLDC (you still have it)"))
$MOVED = '- Show proof at each step: test summaries, and screenshots for UI.'
$g3 = TmplCopy { param($t) ($t -replace ('(?m)^' + (Rx $MOVED) + '\r?\n'), '') -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n" + $MOVED) }
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; $r = UpG $g3 $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: a line moved to another section is kept where it was, added once in its new section, and noted' ((Subseq $orig $new) -and ((Cnt $new ('^' + (Rx $MOVED))) -eq 2) -and $r.Out.Contains("the template moved: $MOVED"))
$g4 = TmplCopy { param($t) $t -replace ('(?m)^' + (Rx $OLDC) + '\r?\n'), '' }
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; $r = UpG $g4 $d
Check 'reword: a line the template dropped is never deleted from the owner, and the note says the template no longer has it' (((Txt "$d/CLAUDE.md") -ceq $orig) -and $r.Out.Contains("the template no longer has: $OLDC (you still have it)"))
$d = NewDir; BaseInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace ('(?m)^' + (Rx $OLDC) + '\r?\n'), '') ; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n" + $OLDC))
$orig = Txt "$d/CLAUDE.md"; $r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: an old rule the owner moved to another section is noted with that section, and kept' ((Subseq $orig $new) -and $r.Out.Contains("the template no longer has: $OLDC (you still have it in ## Never") -and ((Cnt $new ('^' + (Rx $NEWC))) -eq 1))
$d = NewDir; BaseInstall $d; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace ('(?m)^' + (Rx $OLDC)), ('```' + "`n$OLDC`n" + '```')); $orig = Txt "$d/CLAUDE.md"
$r = UpG $g $d; $new = Txt "$d/CLAUDE.md"
Check 'reword: a line quoted in a code fence is never rewritten, and the new rule is added outside the fence' ((-not $r.Threw) -and (Subseq $orig $new) -and ((Cnt $new ('^' + (Rx $OLDC))) -eq 1) -and ((Cnt $new ('^' + (Rx $NEWC))) -eq 1))
$ESC = [string][char]27
$g5 = TmplCopy { param($t) $t -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n- bell and escape $([char]27)[31m here") }
$d = NewDir; BaseInstall $d; $r = UpG $g5 $d
Check 'CLAUDE.md lines in the added list are printed without control characters' (($r.Out -cmatch 'added to CLAUDE\.md: - bell and escape') -and -not $r.Out.Contains($ESC))

# An empty, truncated or heading-less base never makes the merge drop owner lines
$d = NewDir; BaseInstall $d; DelLines "$d/CLAUDE.md" "^$PROP"; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") + "my own rule`n"); Put "$d/$BaseDir/CLAUDE.md" ''; $orig = Txt "$d/CLAUDE.md"
$r = Up $d
Check 'empty base: counts as no base, CLAUDE.md is untouched and the owner lines are all there' ((-not $r.Threw) -and ((Txt "$d/CLAUDE.md") -ceq $orig) -and ($r.Out -cmatch 'no recorded base'))
Check 'empty base: the base is rewritten from the template, so the next upgrade merges normally' ((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/$BaseDir/CLAUDE.md"))
$d = NewDir; BaseInstall $d; DelLines "$d/CLAUDE.md" "^$PROP"; Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") + "my own rule`n"); Put "$d/$BaseDir/CLAUDE.md" ((@((Txt "$TmplDir/CLAUDE.md") -split "`n")[0..7]) -join "`n"); $orig = Txt "$d/CLAUDE.md"
$r = Up $d; $new = Txt "$d/CLAUDE.md"
Check 'truncated base: every owner line is still there, in order, and the upgrade works' ((-not $r.Threw) -and (Subseq $orig $new) -and ($new -cmatch '(?m)^my own rule') -and ($new -cmatch ('(?m)^' + (Rx $PROP))))
$d = NewDir; BaseInstall $d; $orig = Txt "$d/CLAUDE.md"; Put "$d/$BaseDir/CLAUDE.md" "  `n`t`n"; $r = Up $d
Check 'base: a whitespace-only base CLAUDE.md counts as no base: CLAUDE.md untouched, template saved beside it' ((-not $r.Threw) -and ((Txt "$d/CLAUDE.md") -ceq $orig) -and ($r.Out -cmatch 'has no recorded base') -and (Test-Path "$d/CLAUDE.harness.md"))
$d = NewDir; BaseInstall $d; Put "$d/$BaseDir/CLAUDE.md" ("no headings here`n```````n## only in a fence`n```````n"); $r = Up $d
Check 'base: a base with no ## line outside a fence counts as no base' (($r.Out -cmatch 'has no recorded base') -and (Test-Path "$d/CLAUDE.harness.md"))

# No base (a project installed before the base existed): CLAUDE.md is not edited, the template is saved beside it
$d = NewDir; OldInstall $d; DelLines "$d/CLAUDE.md" "^$PROP"; $keepC = Sha "$d/CLAUDE.md"; $r = Up $d
Check 'no base: CLAUDE.md is untouched, the template is saved as CLAUDE.harness.md and the user is told how to compare' ((-not $r.Threw) -and ((Sha "$d/CLAUDE.md") -ceq $keepC) -and ((Sha "$TmplDir/CLAUDE.md") -ceq (Sha "$d/CLAUDE.harness.md")) -and $r.Out.Contains('CLAUDE.md has no recorded base, so it was not changed. Compare it with CLAUDE.harness.md by hand (diff CLAUDE.md CLAUDE.harness.md).'))
$r = Up $d
Check 'no base: the second run does not put back a line the base already knew about' (((Txt "$d/CLAUDE.md") -notmatch ('(?m)^' + (Rx $PROP))) -and ($r.Out -cmatch 'Already up to date') -and ($r.Out -cnotmatch 'no recorded base'))
$g6 = TmplCopy { param($t) $t -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n- a rule from a newer template") }
$r = UpG $g6 $d
Check 'no base: once the base exists, a later upgrade merges what is new in the template' (((Txt "$d/CLAUDE.md") -cmatch '(?m)^- a rule from a newer template') -and ((Txt "$d/$BaseDir/CLAUDE.md") -cmatch '(?m)^- a rule from a newer template'))
$d = NewDir; OldInstall $d; Put "$d/CLAUDE.harness.md" "my own`n"; $r = Up $d
Check 'no base: an existing CLAUDE.harness.md is not overwritten, and that is said' (((Txt "$d/CLAUDE.harness.md").Trim() -ceq 'my own') -and ($r.Out -cmatch 'CLAUDE\.harness\.md already exists'))
$d = NewDir; OldInstall $d; $r = Up $d
Check 'no base: the base-recorded note is printed once, saying unmerged lines count as removed' ((@($r.Out -split "`n" | Where-Object { $_ -cmatch 'recorded from the new template' }).Count -eq 1) -and (@($r.Out -split "`n" | Where-Object { $_ -cmatch 'count as removed' }).Count -eq 1) -and ($r.Out -cmatch '(?m)^The base is now recorded.*count as removed by you'))

# --- Upgrade: a replaced or kept settings.json that has deny rules the template lacks ---
$DENYJSON = "{`"permissions`":{`"deny`":[`n  `"Read(.env)`",`n  `"Bash(rm -rf *)`"`n]}}`n"
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json $DENYJSON.TrimEnd(); $r = Up $d; $b = BackupOf $d
Check 'deny: a replaced settings.json with a deny rule the template lacks gets a warning naming the file and the backup' (($r.Out -cmatch 'Warning: \.claude/settings\.json has deny rules') -and $r.Out.Contains('Bash(rm -rf *)') -and $r.Out.Contains((Split-Path -Leaf $b) + '/.claude/settings.json') -and -not $r.Out.Contains('Read(.env)"'))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json '{"old":1}'; Put "$d/.claude/settings.json" $DENYJSON; $r = Up $d
Check 'deny: a kept settings.json gets the warning too' (((Txt "$d/.claude/settings.json").Contains('Bash(rm -rf *)')) -and ($r.Out -cmatch 'Warning: \.claude/settings\.json has deny rules') -and ($r.Out -cmatch 'incoming'))
$MARKERJSON = '{"permissions":{"deny":["Read(.env)","Edit(/docs/plan/APPROVED)"]}}'
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json $MARKERJSON; $r = Up $d; $b = BackupOf $d
Check 'deny: an unmodified old settings.json with the marker in deny is replaced, backed up, and the warning names the marker' (((Sha "$TmplDir/.claude/settings.json") -ceq (Sha "$d/.claude/settings.json")) -and ((Txt "$b/.claude/settings.json").Contains('Edit(/docs/plan/APPROVED)')) -and $r.Out.Contains('Edit(/docs/plan/APPROVED)') -and $r.Out.Contains('moved from deny to ask on purpose') -and -not $r.Out.Contains('still denies'))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json '{"old":1}'; Put "$d/.claude/settings.json" "$MARKERJSON`n"; $mine = Txt "$d/.claude/settings.json"; $r = Up $d; $b = BackupOf $d
Check 'deny: an owner-modified settings.json with the marker in deny is kept, the new one is in incoming/, and the warning names the marker' (((Txt "$d/.claude/settings.json") -ceq $mine) -and ((Sha "$TmplDir/.claude/settings.json") -ceq (Sha "$b/incoming/.claude/settings.json")) -and $r.Out.Contains('Edit(/docs/plan/APPROVED)') -and $r.Out.Contains("Your kept settings.json still denies Edit(/docs/plan/APPROVED). Move it to permissions.ask, as in $b/incoming/.claude/settings.json.") -and -not $r.Out.Contains('moved from deny to ask on purpose'))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json '{"permissions":{"deny":["Read(.env)"]}}'; $r = Up $d
Check 'deny: no warning when every deny rule is in the new template' (((Sha "$TmplDir/.claude/settings.json") -ceq (Sha "$d/.claude/settings.json")) -and ($r.Out -cnotmatch 'Warning: \.claude/settings\.json'))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json ('{"permissions":{"deny":["Bash(\u001b[31mevil)"]}}'); $r = Up $d
Check 'deny: a control character in a deny entry (JSON escape) is not printed' (($r.Out -cmatch 'Warning: \.claude/settings\.json has deny rules') -and -not $r.Out.Contains($ESC))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json ("{`"permissions`":{`"deny`":[`n  `"Bash(" + $ESC + "[31mraw)`"`n]}}"); $r = Up $d
Check 'deny: a raw control character (invalid JSON, so the text fallback) is not printed' (($r.Out -cmatch 'has deny rules') -and $r.Out.Contains('Bash([31mraw)') -and -not $r.Out.Contains($ESC))
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json ($DENYJSON.TrimEnd() + ' trailing'); $r = Up $d
Check 'deny: invalid JSON still names the extra rule through the text fallback' ($r.Out.Contains('Bash(rm -rf *)') -and -not $r.Out.Contains('Read(.env)"'))

# --- Upgrade: refusals, failures and byte exactness. Each fault is injected into a patched copy of install.ps1 (never into the real one). ---
function PatchInst([string]$old, [string]$new) {
  $g = NewDir; Copy-Item $TmplDir (Join-Path $g 'template') -Recurse
  $t = [IO.File]::ReadAllText((Join-Path $Root 'install.ps1'))
  if (-not $t.Contains($old)) { throw "PatchInst: not found in install.ps1: $old" }
  [IO.File]::WriteAllText((Join-Path $g 'install.ps1'), $t.Replace($old, $new))
  Join-Path $g 'install.ps1'
}
function TmpLeft($d) { @(Get-ChildItem -LiteralPath $d -Recurse -Force -File | Where-Object { $_.Name -like '*.harness-tmp.*' }).Count }
function Link($path, $target) { New-Item -ItemType SymbolicLink -Path $path -Target $target -ErrorAction Stop | Out-Null }

# UTF-16 CLAUDE.md: refused before anything is looked at
$d = NewDir; BaseInstall $d; $t16 = Txt "$d/CLAUDE.md"
[IO.File]::WriteAllText("$d/CLAUDE.md", $t16, [Text.Encoding]::Unicode); $h16 = Sha "$d/CLAUDE.md"; $r = Up $d
Check 'utf-16: a CLAUDE.md with a UTF-16 BOM stops the upgrade and nothing is changed' ($r.Threw -and ($r.Err -cmatch 'CLAUDE\.md is not UTF-8 \(it looks like UTF-16\)\. Save it as UTF-8 and run -Upgrade again\. Nothing was changed\.') -and ((Sha "$d/CLAUDE.md") -ceq $h16) -and -not (Test-Path "$d/.harness-backup"))
[IO.File]::WriteAllText("$d/CLAUDE.md", $t16, (New-Object System.Text.UnicodeEncoding $true, $true)); $r = Up $d
Check 'utf-16: a big-endian BOM stops it too' ($r.Threw -and ($r.Err -cmatch 'looks like UTF-16'))
[IO.File]::WriteAllText("$d/CLAUDE.md", $t16, (New-Object System.Text.UnicodeEncoding $false, $false)); $r = Up $d
Check 'utf-16: with no BOM, a NUL byte stops it' ($r.Threw -and ($r.Err -cmatch 'looks like UTF-16'))

# A template reword between an en dash and an em dash (non-ASCII, through the Latin-1 round trip) replaces the line in place
$EN = [string][char]0x2013; $EM = [string][char]0x2014; $NEVERLOG = '- Never log tokens, API keys or presigned URLs.'
$gd = TmplCopy { param($t) $t -replace ('(?m)^' + (Rx $NEVERLOG)), "- Never log tokens $EM ever." }
$d = NewDir; BaseInstall $d; $se = "- Never log tokens $EN ever."
Put "$d/CLAUDE.md" ((Txt "$d/CLAUDE.md") -replace ('(?m)^' + (Rx $NEVERLOG)), $se); Put "$d/$BaseDir/CLAUDE.md" ((Txt "$d/$BaseDir/CLAUDE.md") -replace ('(?m)^' + (Rx $NEVERLOG)), $se)
$orig = Txt "$d/CLAUDE.md"; $n0 = LineIdx $orig ('^' + (Rx $se)); $r = UpG $gd $d; $new = Txt "$d/CLAUDE.md"
Check 'dashes: a line the template changed from an en dash to an em dash is replaced in place, not duplicated' ((-not $r.Threw) -and ((LineIdx $new ('^' + (Rx "- Never log tokens $EM ever."))) -eq $n0) -and -not $new.Contains($EN) -and ((Cnt $new (Rx "- Never log tokens $EM ever.")) -eq 1))

# Bytes: an owner CLAUDE.md with a UTF-8 BOM, e acute, a right quote, an em dash and a lone 0xFF byte is kept exactly, and the added line is the template's bytes
$l1 = [Text.Encoding]::GetEncoding(28591); $NEWR = '- new rule caf' + [char]0xE9 + ' ' + [char]0x2019 + ' ' + $EM
$gb = TmplCopy { param($t) $t -replace '(?m)^(- Never add a dependency[^\r\n]*)', ('$1' + "`n" + $NEWR) }
$d = NewDir; BaseInstall $d
$ob = [IO.File]::ReadAllBytes("$d/CLAUDE.md"); $extra = [byte[]](0x2D, 0x20, 0xC3, 0xA9, 0x20, 0xE2, 0x80, 0x99, 0x20, 0xE2, 0x80, 0x94, 0x20, 0xFF, 0x0A)
$owner = [byte[]]([byte[]](0xEF, 0xBB, 0xBF) + $ob + $extra); [IO.File]::WriteAllBytes("$d/CLAUDE.md", $owner)
$r = UpG $gb $d; $nb = [IO.File]::ReadAllBytes("$d/CLAUDE.md"); $oS = $l1.GetString($owner); $nS = $l1.GetString($nb)
$needle = $l1.GetString([Text.Encoding]::UTF8.GetBytes($NEWR)); $tS = $l1.GetString([IO.File]::ReadAllBytes("$gb/template/CLAUDE.md"))
Check 'bytes: every owner line is kept byte for byte and in order (BOM, UTF-8 text, a lone 0xFF)' ((-not $r.Threw) -and (Subseq $oS $nS) -and (($nb[0..2] -join ',') -ceq '239,187,191') -and ([Array]::IndexOf($nb, [byte]255) -ge 0))
Check 'bytes: the added line is the template line, byte for byte, once' ($tS.Contains($needle) -and ($nS.Contains($needle)) -and (($nS.Split([string[]]@($needle), [StringSplitOptions]::None).Count - 1) -eq 1))

# A merge that would lose an owner line is refused by Test-OwnerKept
$inst = PatchInst '$res = Merge-Build ($text.Contains("`r"))' '$res = Merge-Build ($text.Contains("`r")); $res.RemoveAt(5)'
$d = NewDir; BaseInstall $d; Both $d "^$PROP"; $h0 = Sha "$d/CLAUDE.md"; $r = Up $d @{} $null $inst
Check 'owner_kept: a merge that would lose an owner line is refused, CLAUDE.md is as it was, nothing else changed' ($r.Threw -and ($r.Err -cmatch 'would have lost some of your lines, so CLAUDE\.md was not changed') -and ((Sha "$d/CLAUDE.md") -ceq $h0) -and -not (Test-Path "$d/.harness-backup"))

# CLAUDE.md edited after the merge was worked out: refused, the edit is kept, no temp file is left
$inst = PatchInst '# The merge was computed from the file as it was then.' '[IO.File]::AppendAllText($claude, "edited meanwhile`n"); # The merge was computed from the file as it was then.'
$d = NewDir; BaseInstall $d; Both $d "^$PROP"; $r = Up $d @{} $null $inst; $tl = @([IO.File]::ReadAllLines("$d/CLAUDE.md"))
Check 'stale merge: CLAUDE.md edited after the merge was computed is refused, the edit is kept, no temp file is left' ($r.Threw -and ($r.Err -cmatch 'CLAUDE\.md changed while the upgrade ran') -and ($tl[$tl.Count - 1] -ceq 'edited meanwhile') -and ((Txt "$d/CLAUDE.md") -cnotmatch ('(?m)^' + (Rx $PROP))) -and ((TmpLeft $d) -eq 0))

# A failed write: says the upgrade stopped, names the backup, leaves no temp file
$inst = PatchInst 'if (Exists $dest) { [IO.File]::Replace(' 'if ($dest -like ''*code-reviewer.md'') { throw ''injected failure'' }; if (Exists $dest) { [IO.File]::Replace('
$d = NewDir; BaseInstall $d; Age $d .claude/agents/code-reviewer.md 'old reviewer'; $r = Up $d @{} $null $inst; $b = BackupOf $d
Check 'apply: a write that fails says the upgrade stopped, names the backup and leaves no temp file' ($r.Threw -and ($b -ne '') -and ($r.Out -cmatch ('Upgrade stopped part way\. Your old files are in .*' + [regex]::Escape((Split-Path -Leaf $b)) + '\. Restore from there\.')) -and ($r.Err -cmatch 'Could not write \.claude/agents/code-reviewer\.md') -and ((TmpLeft $d) -eq 0) -and ((Txt "$b/.claude/agents/code-reviewer.md").Trim() -ceq 'old reviewer'))

# A read-only CLAUDE.md is merged and stays read-only
$d = NewDir; BaseInstall $d; Both $d "^$PROP"; Set-ItemProperty -LiteralPath "$d/CLAUDE.md" -Name IsReadOnly -Value $true; $r = Up $d; $ro = (Get-Item -LiteralPath "$d/CLAUDE.md").IsReadOnly
Set-ItemProperty -LiteralPath "$d/CLAUDE.md" -Name IsReadOnly -Value $false
Check 'read-only: a read-only CLAUDE.md is merged, and is read-only afterwards' ((-not $r.Threw) -and ((Txt "$d/CLAUDE.md") -cmatch ('(?m)^' + (Rx $PROP))) -and $ro -and ((TmpLeft $d) -eq 0))

# Source swapped for a link around the backup copy (skipped when links cannot be made)
if ($canLink) {
  $swap = 'if ($rel -ceq ''.claude/agents/developer.md'') { Remove-Item -LiteralPath $from -Force; New-Item -ItemType SymbolicLink -Path $from -Target (Join-Path $Target ''victim.txt'') | Out-Null }; '
  $inst = PatchInst 'if (-not (Test-PlainRel $rel)) { throw $gone }' ($swap + 'if (-not (Test-PlainRel $rel)) { throw $gone }')
  $d = NewDir; BaseInstall $d; Age $d .claude/agents/developer.md 'old developer'; Put "$d/victim.txt" "secret`n"; $r = Up $d @{} $null $inst
  Check 'backup: a source that became a link before its copy stops the upgrade, nothing is written through it' ($r.Threw -and ($r.Err -cmatch 'changed while the upgrade ran') -and (IsLinkT "$d/.claude/agents/developer.md") -and ((Txt "$d/victim.txt").Trim() -ceq 'secret'))
  $inst = PatchInst 'if ((IsLink $from) -or (IsLink $to) -or -not (Test-Path -LiteralPath $to -PathType Leaf)) {' ($swap + 'if ((IsLink $from) -or (IsLink $to) -or -not (Test-Path -LiteralPath $to -PathType Leaf)) {')
  $d = NewDir; BaseInstall $d; Age $d .claude/agents/developer.md 'old developer'; Put "$d/victim.txt" "secret`n"; $r = Up $d @{} $null $inst; $b = BackupOf $d
  Check 'backup: a source that became a link during its copy stops the upgrade and the copy is deleted' ($r.Threw -and ($r.Err -cmatch 'changed while the upgrade ran') -and ($b -ne '') -and -not (Test-Path -LiteralPath "$b/.claude/agents/developer.md") -and ((Txt "$d/victim.txt").Trim() -ceq 'secret'))
  $d = NewDir; OldInstall $d; Put "$d/victim.txt" "secret`n"; Put "$d/never-made.txt" "x"; Link "$d/CLAUDE.harness.md" "$d/never-made.txt"; Remove-Item -LiteralPath "$d/never-made.txt"; $r = Up $d
  Check 'no base: a link where CLAUDE.harness.md goes is not written through, and the existing-file message is printed' ((-not $r.Threw) -and -not (Test-Path -LiteralPath "$d/never-made.txt") -and ($r.Out -cmatch 'CLAUDE\.harness\.md already exists'))
} else { Skip 'link swap checks (symbolic links cannot be created here)' }

# Text from a file is printed without C1 controls or bidi overrides
$d = NewDir; BaseInstall $d; Age $d .claude/settings.json ('{"permissions":{"deny":["Bash(\u202eevil\u0085x)"]}}'); $r = Up $d
Check 'deny: a C1 control and a bidi override in a deny entry are not printed' (($r.Out -cmatch 'has deny rules') -and $r.Out.Contains('Bash(evilx)') -and -not $r.Out.Contains([string][char]0x202E) -and -not $r.Out.Contains([string][char]0x85))

# --- Upgrade in a git repo: refuses over uncommitted edits, commits only what it changed ---
if (Get-Command git -ErrorAction SilentlyContinue) {
  function BaseRepo { $r = NewRepo; Remove-Item "$r/base.txt"; G $r @('add', '-A') | Out-Null; G $r @('commit', '-qm', 'nobase') | Out-Null; Install $r @{ Commit = $true }; $r }
  function OldRepo { $r = BaseRepo; G $r @('rm', '-rqf', $BaseDir) | Out-Null; G $r @('commit', '-qm', 'strip base') | Out-Null; $r }
  function UpC($d, $extra = @{}) { $e = @{ Commit = $true }; foreach ($k in $extra.Keys) { $e[$k] = $extra[$k] }; Up $d $e }
  function Cm($d, $m) { G $d @('commit', '-qam', $m) | Out-Null }
  function Subjects($d, $range) { @(G $d @('log', '--format=%s', $range) | ForEach-Object { "$_" }) }
  function Changed($d, $a, $b) { @(G $d @('diff', '--name-only', $a, $b) | ForEach-Object { "$_" }) }
  function Porc($d) { @(G $d @('status', '--porcelain') | ForEach-Object { "$_" }) }
  function ExcludeOf($d) { $x = "$(G $d @('rev-parse', '--git-path', 'info/exclude'))".Trim(); if ([IO.Path]::IsPathRooted($x)) { $x } else { Join-Path $d $x } }
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; Add-Content "$d/.claude/agents/developer.md" 'my edit'; Put "$d/notes.txt" "unrelated`n"; $c0 = Count $d
  $r = UpC $d
  Check 'git: an uncommitted edit to a file it would replace stops the upgrade, nothing changed' ($r.Threw -and ($r.Err -match 'commit or stash') -and ($r.Err -match 'agents/developer\.md') -and ((Txt "$d/.claude/agents/developer.md") -match 'my edit') -and -not (Test-Path "$d/.harness-backup") -and ((Count $d) -eq $c0))
  $d = BaseRepo; Both $d "^$PROP"; Cm $d 'template moved'; Add-Content "$d/CLAUDE.md" 'mine'; $r = UpC $d
  Check 'git: an uncommitted edit to CLAUDE.md stops the upgrade when CLAUDE.md is about to change' ($r.Threw -and ($r.Err -match 'commit or stash') -and ($r.Err -match 'CLAUDE\.md') -and ((Txt "$d/CLAUDE.md") -notmatch ('(?m)^' + (Rx $PROP))))
  $d = BaseRepo; Add-Content "$d/CLAUDE.md" 'mine'; $c0 = Count $d; $r = UpC $d
  Check 'git: an uncommitted edit to CLAUDE.md does not block when the upgrade leaves CLAUDE.md alone' ((-not $r.Threw) -and ($r.Out -cmatch 'Already up to date') -and ((Count $d) -eq $c0) -and ((Txt "$d/CLAUDE.md").TrimEnd() -cmatch 'mine$'))

  $d = BaseRepo; Age $d .claude/agents/developer.md stale; Both $d "^$PROP"; Cm $d 'stale'
  Put "$d/notes.txt" "unrelated`n"; Put "$d/docs/wip.md" "wip`n"; $b0 = (Head $d)
  $r = UpC $d; $ch = Changed $d $b0 HEAD
  Check 'git: commits the replaced files and CLAUDE.md in numbered upgrade commits' ((-not $r.Threw) -and (@(Subjects $d "$b0..HEAD" | Where-Object { $_ -cmatch '^Upgrade BC Guides harness \(part [12] of 2\)$' }).Count -eq 2) -and ($ch -ccontains '.claude/agents/developer.md') -and ($ch -ccontains 'CLAUDE.md') -and ($r.Out -cmatch '(?m)^Committed \d+ changed files') -and -not (Subjects $d "$b0..HEAD" | Where-Object { $_ -match 'Add BC Guides' }))
  $pc = Porc $d
  Check 'git: an unrelated dirty file stays dirty and is not committed' (($pc -ccontains '?? notes.txt') -and ($pc -ccontains '?? docs/wip.md') -and -not ($ch -ccontains 'notes.txt'))
  Check 'git: the backup folder is not committed and not staged' ((Test-Path "$d/.harness-backup") -and ("$(G $d @('ls-files'))" -notmatch 'harness-backup') -and ((Staged $d).Count -eq 0))
  Check 'git: the working tree matches the template after the commit' (((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and (@(G $d @('status', '--porcelain', '.claude', 'CLAUDE.md')).Count -eq 0))
  $c1 = Count $d; $r = UpC $d
  Check 'git: a second upgrade makes no commit' (($r.Out -cmatch 'Already up to date') -and ((Count $d) -eq $c1))
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; $r = Up $d @{ CommitAnswer = '' }
  Check 'git: asks before committing, and Enter means yes' ((Subjects $d 'HEAD' | Select-Object -First 1) -cmatch '^Upgrade BC Guides harness')
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; $c1 = Count $d; $r = Up $d @{ NoCommit = $true }
  Check 'git: -NoCommit leaves the changes uncommitted and does not print the install trailer' (((Count $d) -eq $c1) -and ($r.Out -cnotmatch 'Commit the new harness files') -and (@(Porc $d | Where-Object { $_ -match 'developer\.md' }).Count -gt 0))
  $d = OldRepo; $b1 = (Head $d)
  foreach ($f in @(G $d @('ls-files', '.claude', '.github') | Where-Object { $_ -is [string] })) { [IO.File]::WriteAllText("$d/$f", '') }
  $mine = "$(NewDir)/CODEOWNERS"; Put $mine "* @owner-edit`n"; Copy-Item $mine "$d/.github/CODEOWNERS" -Force
  Cm $d 'empty the old files'; $b2 = (Head $d); $r = UpC $d
  $big = 0
  foreach ($c in @(G $d @('rev-list', '--no-merges', "$b2..HEAD"))) {
    $tot = 0
    foreach ($ln in @(G $d @('show', '--numstat', '--format=', "$c"))) { if (("$ln" -match '^(\d+)\s+(\d+)\s+(.*)$') -and ($Matches[3] -notlike '.claude/skills/security-audit/*')) { $tot += [int]$Matches[1] + [int]$Matches[2] } }  # CI leaves the vendored security-audit skill out of the count
    if ($tot -gt 400) { $big++ }
  }
  $n = [int]("$(G $d @('rev-list', '--count', "$b2..HEAD"))".Trim())
  Check 'git: emptied old files: every commit is 400 changed lines or fewer' (($n -gt 0) -and ($big -eq 0))
  Check 'git: emptied old files: several commits, numbered, nothing left over' (($n -gt 2) -and ((Subjects $d 'HEAD' | Select-Object -First 1) -cmatch "^Upgrade BC Guides harness \(part $n of $n\)$") -and (@(Porc $d | Where-Object { $_ -notmatch 'harness-backup|CLAUDE\.harness\.md' }).Count -eq 0))
  Check 'git: emptied old files: the files match the template again' (@(Changed $d $b1 HEAD | Where-Object { ($_ -match '^(\.claude|\.github)/') -and ($_ -notmatch 'harness-base') -and ($_ -notin '.github/new-dependency-allowlist.txt', '.github/CODEOWNERS') }).Count -eq 0)
  Check "git: emptied old files: the owner's edited CODEOWNERS is kept byte for byte" ((Sha $mine) -ceq (Sha "$d/.github/CODEOWNERS"))

  # A small edit to a big tracked file counts as its changed lines, not its length
  $g8 = NewDir; Copy-Item (Join-Path $Root 'install.ps1') $g8; CopySecrets $g8; Copy-Item $TmplDir (Join-Path $g8 'template') -Recurse
  $bigText = ((1..300 | ForEach-Object { "line $_" }) -join "`n") + "`n"
  Put "$g8/template/.claude/skills/steward/big-a.md" $bigText; Put "$g8/template/.claude/skills/steward/big-b.md" $bigText
  $d = OldRepo; Put "$d/.claude/skills/steward/big-a.md" ($bigText -replace 'line 5\n', "old five`n"); Put "$d/.claude/skills/steward/big-b.md" ($bigText -replace 'line 7\n', "old seven`n")
  G $d @('add', '-A') | Out-Null; G $d @('commit', '-qm', 'bigs') | Out-Null; $b3 = (Head $d)
  $r = Up $d @{ Commit = $true } $null (Join-Path $g8 'install.ps1')
  Check 'git: two big files with a one line change each fit in one commit, the base record in a second (weight is the diff)' (([int]("$(G $d @('rev-list', '--count', "$b3..HEAD"))".Trim()) -eq 2) -and ((Subjects $d 'HEAD' | Select-Object -First 1) -cmatch 'part 2 of 2') -and ("$(G $d @('show', '--name-only', '--format=', 'HEAD~1'))" -match 'big-a\.md'))

  # Hardening
  $d = BaseRepo; Age $d .claude/agents/developer.md stale; Cm $d 'stale'; Put "$d/.git/HEAD" "garbage`n"; $r = UpC $d
  Check 'git: when git status itself fails the upgrade refuses and changes nothing' ($r.Threw -and ($r.Err -match 'could not read the git status') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale') -and -not (Test-Path "$d/.harness-backup"))
  function SubRepo { $g = NewRepo; New-Item -ItemType Directory "$g/pkg" | Out-Null; BaseInstall "$g/pkg"; $g }
  $g = SubRepo; Age "$g/pkg" .claude/agents/developer.md 'stale'; Put "$g/.git/HEAD" "garbage`n"; $r = UpC "$g/pkg"
  Check 'git: an upgrade in a subfolder of a repo whose .git git cannot use is refused and nothing changes' ($r.Threw -and ($r.Err -match 'could not read the git status') -and $r.Err.Contains("it has a .git at $(Join-Path $g '.git') but") -and ((Txt "$g/pkg/.claude/agents/developer.md").Trim() -ceq 'stale') -and -not (Test-Path "$g/pkg/.harness-backup"))
  $p0 = NewDir; $esc = if ($OnWin) { '' } else { [string][char]27 }; $q = Join-Path $p0 ('a' + $esc + 'b' + [char]0x85 + 'c' + [char]0x202E + 'd'); $g = SubRepo; Move-Item $g $q; Put "$q/.git/HEAD" "garbage`n"; $r = UpC "$q/pkg"
  Check 'git: a parent folder name with ESC (off Windows only: a Windows folder name cannot hold it), a C1 character and U+202E is not printed in the refusal message' ($r.Threw -and ($r.Err -match 'could not read the git status') -and -not $r.Err.Contains([string][char]27) -and -not $r.Err.Contains([string][char]0x85) -and -not $r.Err.Contains([string][char]0x202E) -and $r.Err.Contains("it has a .git at $(Join-Path (Join-Path $p0 'abcd') '.git') but"))
  $g = SubRepo; SetStack "$g/pkg" 'Go'; Put "$g/.git/HEAD" "garbage`n"; $r = UpC "$g/pkg"
  Check 'rust-only: the Rust-only file there is kept' (($r.Out -cmatch 'kept rust-toolchain\.toml \(Rust only, uncommitted changes\)') -and ((Sha "$TmplDir/rust-toolchain.toml") -ceq (Sha "$g/pkg/rust-toolchain.toml")))
  $rngG = SeedRng 20260216; $bad = 0; $nref = 0
  for ($n = 0; $n -lt 15; $n++) {
    $depth = $rngG.Next(5); $lvl = $rngG.Next($depth + 2); $dirs = @(NewDir); $t = $dirs[0]
    for ($i = 0; $i -lt $depth; $i++) { $t = Join-Path $t "l$i"; $dirs += $t }
    New-Item -ItemType Directory -Force $t | Out-Null; BaseInstall $t; Age $t .claude/agents/developer.md 'stale'
    if ($lvl -le $depth) { if ($rngG.Next(2) -eq 0) { Put "$($dirs[$lvl])/.git" "garbage`n" } else { New-Item -ItemType Directory "$($dirs[$lvl])/.git" | Out-Null } }
    $r = UpC $t
    if ($lvl -le $depth) { $nref++; if (-not ($r.Threw -and ($r.Err -match 'could not read the git status') -and ((Txt "$t/.claude/agents/developer.md").Trim() -ceq 'stale'))) { $bad++ } }
    elseif ($r.Threw -or ($r.All -match 'could not read the git status')) { $bad++ }
  }
  Check "git: property: an upgrade is refused exactly when a .git sits at or above the target and git cannot use it (15 seeded cases, depth 0 to 4, $nref refused)" (($bad -eq 0) -and ($nref -gt 0) -and ($nref -lt 15))
  $nl = "`n"; $dang = '/nonexistent-dangling-target'
  if ($canLink -and -not $OnWin) {
    $t = Join-Path (NewDir) 'pkg'; New-Item -ItemType Directory $t | Out-Null; BaseInstall $t; New-Item -ItemType SymbolicLink -Path "$t/.git" -Target $dang | Out-Null; $r = UpC $t
    Check 'git: a dangling .git symlink at the target is refused and the message names it' ($r.Threw -and ($r.Err -match 'could not read the git status') -and $r.Err.Contains("it has a .git at $t/.git but"))
  }
  if (-not $OnWin) {
    $r0 = NewDir; $p = Join-Path $r0 "par$nl"; New-Item -ItemType Directory "$p/pkg", "$p/.git" | Out-Null; BaseInstall "$p/pkg"; $r = UpC "$p/pkg"
    Check 'git: a parent folder whose name ends in a newline and holds a broken .git is refused' ($r.Threw -and $r.Err.Contains("it has a .git at $(Join-Path $r0 'par')/.git but"))
    $r0 = NewDir; $t = Join-Path $r0 "l0$nl"; New-Item -ItemType Directory "$t/.git" | Out-Null; BaseInstall $t; $r = UpC $t
    Check 'git: a target whose own name ends in a newline and holds a broken .git is refused' ($r.Threw -and (Test-Path -LiteralPath "$t/.claude") -and -not (Test-Path -LiteralPath "$r0/l0/.claude") -and $r.Err.Contains("it has a .git at $(Join-Path $r0 'l0')/.git but"))
  }
  if ($canLink -and -not $OnWin) {
    $r0 = (Get-Item -LiteralPath (NewDir)).FullName; New-Item -ItemType Directory "$r0/real/pkg", "$r0/real/.git" | Out-Null; BaseInstall "$r0/real/pkg"; New-Item -ItemType SymbolicLink -Path "$r0/link" -Target "$r0/real" | Out-Null
    $r = UpC "$r0/link/pkg"; $phys = (Get-Item -LiteralPath "$r0/real").ResolveLinkTarget($true); if (-not $phys) { $phys = Get-Item -LiteralPath "$r0/real" }
    Check 'git: a broken .git above the physical target but not above its symlinked path is refused' ($r.Threw -and $r.Err.Contains("it has a .git at $($phys.FullName)/.git but"))
  }
  $rngN = SeedRng 20260219; $bad = 0; $nref = 0; $kinds = if ($canLink -and -not $OnWin) { 3 } else { 2 }
  for ($n = 0; $n -lt 20; $n++) {
    $depth = $rngN.Next(5); $lvl = $rngN.Next($depth + 2); $nlv = $rngN.Next($depth + 1); $kind = $rngN.Next($kinds); $t = NewDir; $dirs = @($t)
    if (($n % 4) -eq 0) { $depth = 2 + $rngN.Next(3); $nlv = $rngN.Next($depth - 1); $lvl = $nlv + 1 }
    for ($i = 0; $i -lt $depth; $i++) { $t = Join-Path $t $(if (($i -eq $nlv) -and -not $OnWin) { "l$i$nl" } else { "l$i" }); $dirs += $t }
    New-Item -ItemType Directory -Force $t | Out-Null; BaseInstall $t
    if ($lvl -le $depth) { switch ($kind) { 0 { Put "$($dirs[$lvl])/.git" "garbage`n" } 1 { New-Item -ItemType Directory "$($dirs[$lvl])/.git" | Out-Null } default { New-Item -ItemType SymbolicLink -Path "$($dirs[$lvl])/.git" -Target $dang | Out-Null } } }
    $r = UpC $t
    if ($lvl -le $depth) { $nref++; if (-not ($r.Threw -and ($r.Err -match 'could not read the git status'))) { $bad++ } }
    elseif ($r.Threw -or ($r.All -match 'could not read the git status')) { $bad++ }
  }
  Check "git: property: a dangling .git symlink or a newline-ending parent name at any level is refused exactly when a .git sits at or above the target (20 seeded cases, depth 0 to 4, $nref refused)" (($bad -eq 0) -and ($nref -gt 0) -and ($nref -lt 20))
  $d = OldRepo; G $d @('rm', '-q', '--cached', '.claude/agents/developer.md') | Out-Null; Cm $d 'untrack'; Put "$d/.claude/agents/developer.md" "stale`n"; $r = UpC $d; $b = BackupOf $d
  Check 'git: an untracked harness file does not block, it is backed up and replaced' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")) -and ((Txt "$b/.claude/agents/developer.md").Trim() -ceq 'stale'))
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; Put (ExcludeOf $d) "git ignore me`n"
  $r = UpC $d; $ex = ExcludeOf $d; $r2 = UpC $d
  Check 'git: .harness-backup/ goes into info/exclude once' ((@([IO.File]::ReadAllLines($ex) | Where-Object { $_ -ceq '.harness-backup/' }).Count -eq 1) -and ((Txt $ex) -match 'git ignore me'))
  Check 'git: adding .harness-backup/ to info/exclude is said' ($r.Out -match 'info[\\/]exclude')
  Check 'git: .harness-backup/ has a .gitignore inside' ((Test-Path "$d/.harness-backup/.gitignore") -and ((Txt "$d/.harness-backup/.gitignore").Trim() -ceq '*'))
  Check 'git: the backup folder and CLAUDE.harness.md do not show in git status' (@(Porc $d | Where-Object { ($_ -match 'harness-backup') -or ($_ -match 'CLAUDE\.harness\.md') }).Count -eq 0)
  # A CRLF info/exclude (Windows editors) that already lists the folder is not appended to again
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; Put (ExcludeOf $d) ".harness-backup/`r`n"; $r = UpC $d
  Check 'git: a CRLF info/exclude that already has .harness-backup/ is not given a second entry' (@([IO.File]::ReadAllLines((ExcludeOf $d)) | Where-Object { $_.TrimEnd("`r") -ceq '.harness-backup/' }).Count -eq 1)
  $r = NewRepo; New-Item -ItemType Directory "$r/pkg/app" -Force | Out-Null; Install "$r/pkg/app" @{ Commit = $true }
  G $r @('rm', '-rqf', 'pkg/app/.claude/harness-base') | Out-Null; G $r @('commit', '-qm', 'strip') | Out-Null
  Put "$r/pkg/app/.claude/agents/developer.md" "stale`n"; Cm $r 'stale'; Put "$r/mine.txt" "mine`n"; $b4 = (Head $r)
  $o = UpC "$r/pkg/app"; $ch = Changed $r $b4 HEAD
  Check 'git: a target below the top of the repo upgrades and commits under its own prefix' ((-not $o.Threw) -and ($ch -ccontains 'pkg/app/.claude/agents/developer.md') -and ($ch -ccontains 'pkg/app/.claude/harness-base/manifest.sha256') -and -not ($ch -ccontains 'mine.txt') -and ($o.Out -cmatch '(?m)^Committed'))
  $d = BaseRepo; Add-Content "$d/$BaseDir/CLAUDE.md" '- edited'; $r = UpC $d
  Check 'git: a base that differs from HEAD stops the upgrade and the message names the folder' ($r.Threw -and $r.Err.Contains($BaseDir) -and ($r.Err -match 'Nothing was changed') -and -not (Test-Path "$d/.harness-backup"))
  $d = NewRepo; Install $d @{ NoCommit = $true }; Put "$d/.claude/agents/developer.md" "stale`n"; $r = Up $d
  Check 'git: an untracked base stops the upgrade the same way' ($r.Threw -and $r.Err.Contains($BaseDir) -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale'))
  $d = NewRepo; Put "$d/.gitignore" ".claude/`n"; Cm $d 'ignore'; Install $d @{ NoCommit = $true }; Put "$d/.claude/agents/developer.md" "stale`n"; $r = Up $d
  Check 'git: an untracked base that is ignored does not stop the upgrade' ((-not $r.Threw) -and ($r.Out -cmatch '(?m)^Upgrade: '))
  $d = NewRepo; Put "$d/.gitignore" ".claude/harness-base/`n"; Cm $d 'ignore'; Install $d @{ NoCommit = $true }; G $d @('add', '-f', '.claude/agents') | Out-Null; Put "$d/.claude/agents/developer.md" "stale`n"; G $d @('add', '-f', '.claude/agents') | Out-Null; G $d @('commit', '-qm', 'agents') | Out-Null; $r = Up $d
  Check 'git: an ignored base folder alone is trusted the same way' ((-not $r.Threw) -and ($r.Out -cmatch '(?m)^Upgrade: '))
  $d = OldRepo; Put "$d/.claude/agents/developer.md" "stale`n"; Cm $d 'stale'; Put "$d/staged.txt" "staged`n"; G $d @('add', 'staged.txt') | Out-Null; $c0 = Count $d
  $r = UpC $d
  Check "git: staged changes stop the upgrade before anything is written, in the installer's words" ($r.Threw -and ($r.Err -match 'you have staged changes, and the installer leaves them alone\. Commit or unstage them first') -and ((Txt "$d/.claude/agents/developer.md").Trim() -ceq 'stale') -and -not (Test-Path "$d/.harness-backup") -and ((Count $d) -eq $c0) -and (((Staged $d) -join "`n") -match 'staged\.txt'))
  $r = Up $d @{ NoCommit = $true }
  Check 'git: with -NoCommit staged changes do not matter' ((-not $r.Threw) -and ((Sha "$TmplDir/.claude/agents/developer.md") -ceq (Sha "$d/.claude/agents/developer.md")))
  $d = OldRepo; $r = UpC $d; $exl = @([IO.File]::ReadAllLines((ExcludeOf $d)))
  Check 'no base: CLAUDE.harness.md is not committed (and is ignored through info/exclude, once), the base files are' ((Test-Path "$d/CLAUDE.harness.md") -and (@(Porc $d | Where-Object { $_ -match 'CLAUDE\.harness\.md' }).Count -eq 0) -and ("$(G $d @('ls-files'))" -notmatch 'CLAUDE\.harness\.md') -and ("$(G $d @('ls-files'))" -match 'harness-base/manifest\.sha256') -and (@($exl | Where-Object { $_ -ceq '/CLAUDE.harness.md' }).Count -eq 1))
} else { Skip 'upgrade git checks (git not found)' }

$tokens = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $Root 'install.ps1'), [ref]$tokens, [ref]$null)
function ImportFn([string[]]$names) { [scriptblock]::Create((@($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in $names }, $true) | ForEach-Object { $_.Extent.Text }) -join "`n")) }
function ImportVar([string]$name) { [scriptblock]::Create($ast.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -ceq $name }, $true).Extent.Text) }
. (ImportVar '$CiRel')
. (ImportVar '$RustOnlyRels')
function RoCount($d) { @($RustOnlyRels | Where-Object { Test-Path -PathType Leaf "$d/$_" }).Count }
function RmRo($d) { foreach ($x in $RustOnlyRels) { Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "$d/$x" } }
function Stk($s) { $d = NewDir; $null = InstallOut $d @{ Stack = $s }; $d }
$d = Stk 'Bash, Python, jq'; Check 'rust-only: a non-Rust stack writes none of the three files' ((RoCount $d) -eq 0)
$d = Stk 'Rust'; Check 'rust-only: a Rust stack writes all three files' ((RoCount $d) -eq 3)
Remove-Item "$d/deny.toml"; $null = InstallOut $d
Check 'rust-only: a plain re-run of a Rust project restores a missing file' (Test-Path "$d/deny.toml")
RmRo $d; Install $d @{ Stack = 'Go'; Reconfigure = $true }
Check 'rust-only: reconfigure answering Go does not copy them' ((RoCount $d) -eq 0)
Check 'rust-only: reconfigure answering Go records Go' ((Txt "$d/CLAUDE.md") -cmatch '(?m)^- Stack: Go')
$null = InstallOut $d
Check 'rust-only: a plain re-run of a Go project does not add the three files' ((RoCount $d) -eq 0)
Put "$d/Cargo.toml" "[package]`n"; $null = InstallOut $d
Check 'rust-only: a recorded Go stack wins over a Cargo.toml on a plain re-run' ((RoCount $d) -eq 0)
SetStack $d "Go$([char]27)[31m"; $o = InstallOut $d
Check 'rust-only: a control character in the recorded stack is not printed on a plain re-run' (($o -cmatch 'Stack: Go') -and -not $o.Contains([string][char]27))
$d = Stk 'Rust + TypeScript'; Check 'rust-only: Rust + TypeScript writes all three files' ((RoCount $d) -eq 3)
$d = Stk 'rust'; Check 'rust-only: a lower-case rust stack writes all three files' ((RoCount $d) -eq 3)
$d = Stk 'Trustless Go'; Check 'rust-only: Trustless Go is not Rust' ((RoCount $d) -eq 0)
$d = NewDir; $o = InstallOut $d @{ Stack = 'Go' }
Check 'rust-only: the question header comes before Copied N files' ($o.IndexOf('A few questions') -ge 0 -and $o.IndexOf('A few questions') -lt $o.IndexOf('Copied '))
function GoStack { $d = NewDir; BaseInstall $d; SetStack $d 'Go'; $d }
function UpY($d, $ans, $inst = $null, $extra = @{}) { $a = @{ NoCommit = $true; RemoveAnswer = $ans }; foreach ($k in $extra.Keys) { $a[$k] = $extra[$k] }; Up $d $a $null $inst }
function Gone($d) { @($RustOnlyRels | Where-Object { Test-Path -LiteralPath "$d/$_" }).Count -eq 0 }
$Q3 = 'Remove these 3 Rust-only files? They are unchanged from the template and this is not a Rust project (Stack: Go). Copies go to the backup. [y/N]: '
$yesAns = @(' YES ', 'y'); $noAns = @('n', '')
$rmChecks = {
$d = GoStack; $r = UpY $d 'y'; $ol = @($r.Out -split "`n"); $qi = [array]::IndexOf($ol, $Q3)
Check 'rust-only: the three unchanged files are listed by path before the single question' ((@($ol | Where-Object { $_ -ceq $Q3 }).Count -eq 1) -and ([array]::IndexOf($ol, '  rust-toolchain.toml') -ge 0) -and ([array]::IndexOf($ol, '  rust-toolchain.toml') -lt $qi) -and ($ol -ccontains '  deny.toml') -and ($ol -ccontains '  .github/workflows/ci.yml') -and ($ol -ccontains 'ci.yml holds the CI checks.'))
$B = BackupOf $d
Check 'rust-only: y removes all three and each has a byte-equal copy in the backup' ((Gone $d) -and (@($RustOnlyRels | Where-Object { (Sha "$TmplDir/$_") -ceq (Sha "$B/$_") }).Count -eq 3) -and ($r.Out -cmatch ('removed deny\.toml \(copy in ' + (Rx $B))) -and ($r.Out -cmatch '3 removed \(Rust only, unchanged\)'))
foreach ($a in $yesAns) {
  $d = GoStack; $r = UpY $d $a
  Check "rust-only: the answer [$a] removes all three" (Gone $d)
}
foreach ($a in $noAns) {
  $d = GoStack; $r = UpY $d $a
  Check "rust-only: the answer [$a] keeps all three and names each" ((RoCount $d) -eq 3 -and (Cnt $r.Out '\(you answered no\)') -eq 3 -and ($r.Out -cmatch 'kept \.github/workflows/ci\.yml \(you answered no\)'))
}
$d = GoStack; Put "$d/deny.toml" "my deny`n"; $r = UpY $d 'y'
Check 'rust-only: a changed file is not listed and is kept, the unchanged ones are removed' (((Txt "$d/deny.toml").Trim() -ceq 'my deny') -and -not (Test-Path "$d/rust-toolchain.toml") -and -not (Test-Path "$d/.github/workflows/ci.yml") -and ($r.Out -cmatch 'Remove these 2') -and (@($r.Out -split "`n") -cnotcontains '  deny.toml'))
$d = GoStack; $env:CLAUDECODE = $null
$o = ($null | & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $Root 'install.ps1') -Target $d -Upgrade -NoCommit 2>&1 | Out-String)
Check 'rust-only: with no answer the files are kept and each is named' ((RoCount $d) -eq 3 -and ($o -cmatch 'kept deny\.toml \(you answered no\)'))
$d = NewDir; BaseInstall $d; SetStack $d 'Rust'; $r = UpY $d 'y'
Check 'rust-only: a Rust stack gets no offer' ((RoCount $d) -eq 3 -and ($r.Out -cnotmatch 'Remove these'))
if ($canLink) {
  $d = GoStack; $inst = PatchInst 'function Remove-UpRustOnly {' 'function Remove-UpRustOnly { Remove-Item -LiteralPath "$Target/deny.toml" -Force; New-Item -ItemType SymbolicLink -Path "$Target/deny.toml" -Target "$Target/rust-toolchain.toml" | Out-Null;'
  $r = UpY $d 'y' $inst
  Check 'rust-only: a file swapped for a link after the question is kept while the others are removed' ((IsLinkT "$d/deny.toml") -and -not (Test-Path "$d/.github/workflows/ci.yml") -and -not (Test-Path "$d/rust-toolchain.toml"))
  Check 'rust-only: the swapped file is reported as a symbolic link' (($r.Out -cmatch 'kept deny\.toml \(Rust only, but it is a symbolic link\)') -and ($r.Out -cmatch 'removed \.github/workflows/ci\.yml'))
  $d = GoStack; $sw = 'Move-Item "$Target/.github/workflows" "$Target/wf-real"; New-Item -ItemType Directory "$Target/decoy" | Out-Null; Copy-Item "$Target/wf-real/ci.yml" "$Target/decoy/ci.yml"; New-Item -ItemType SymbolicLink -Path "$Target/.github/workflows" -Target "$Target/decoy" | Out-Null; '
  $inst = PatchInst 'try { $rc = Invoke-PinnedSh $rel $bkf }' ('if ($rel -ceq ''.github/workflows/ci.yml'') { ' + $sw + '}; try { $rc = Invoke-PinnedSh $rel $bkf }')
  $r = UpY $d 'y' $inst
  Check 'rust-only: a parent folder swapped for a link just before the removal keeps the file and leaves the link target alone' ((IsLinkT "$d/.github/workflows") -and ((Sha "$d/decoy/ci.yml") -ceq (Sha "$TmplDir/.github/workflows/ci.yml")) -and ($r.Out -cmatch 'kept \.github/workflows/ci\.yml \(Rust only, no matching backup copy\)') -and -not (Test-Path "$d/deny.toml"))
} else { Skip 'rust-only swap checks (cannot create a symbolic link here)' }
$d = GoStack; $inst = PatchInst 'if (Test-PlainRel $rel) { Copy-ToBackup $rel }' 'if (Test-PlainRel $rel) { Copy-ToBackup $rel; if ($rel -ceq ''deny.toml'') { [IO.File]::AppendAllText((Join-Path $Target $rel), ''x'') } }'
$r = UpY $d 'y' $inst
Check 'rust-only: a file that changes after its backup copy is kept and reported while the others are removed' ((Test-Path "$d/deny.toml") -and -not (Test-Path "$d/rust-toolchain.toml") -and -not (Test-Path "$d/.github/workflows/ci.yml") -and ($r.Out -cmatch 'kept deny\.toml \(Rust only, but you changed it\)'))
$d = GoStack; $inst = PatchInst 'if (Test-PlainRel $rel) { Copy-ToBackup $rel }' 'if (Test-PlainRel $rel) { Copy-ToBackup $rel; if ($rel -ceq ''deny.toml'') { [IO.File]::AppendAllText((Join-Path $bk $rel), ''x'') } }'
$r = UpY $d 'y' $inst
Check 'rust-only: a backup copy that differs from the file keeps it and says no matching backup copy' ((Test-Path "$d/deny.toml") -and -not (Test-Path "$d/rust-toolchain.toml") -and -not (Test-Path "$d/.github/workflows/ci.yml") -and ($r.Out -cmatch 'kept deny\.toml \(Rust only, no matching backup copy\)'))
$d = GoStack; $inst = PatchInst 'try { $rc = Invoke-PinnedSh $rel $bkf }' 'try { $rc = if ($rel -ceq ''deny.toml'') { 1 } else { Invoke-PinnedSh $rel $bkf } }'
$r = UpY $d 'y' $inst; $B = BackupOf $d
Check 'rust-only: a failing removal stops the upgrade, says where the backup is and lists nothing removed that still exists' ($r.Threw -and ($r.Out -cnotmatch 'removed deny\.toml') -and ($r.Out -cmatch 'Could not remove deny\.toml\.') -and ($r.Out -cmatch ('Upgrade stopped part way\. Your old files are in ' + (Rx $B))) -and (Test-Path "$d/deny.toml"))
if (Get-Command git -ErrorAction SilentlyContinue) {
  $d = NewRepo; BaseInstall $d; SetStack $d 'Go'; Age $d .claude/agents/developer.md 'old dev'; G $d @('add', '-A') | Out-Null; G $d @('commit', '-qm', 'installed') | Out-Null
  $n0 = Count $d; $r = Up $d @{ RemoveAnswer = 'n'; CommitAnswer = 'y' }
  Check 'rust-only: exactly one answer is read for the offer, the next reaches the commit question' ((RoCount $d) -eq 3 -and ((Count $d) -gt $n0) -and ("$(G $d @('log', '-1', '--format=%s'))" -match 'Upgrade'))
  $d = NewRepo; BaseInstall $d; SetStack $d 'Go'; G $d @('add', '-A') | Out-Null; G $d @('commit', '-qm', 'installed') | Out-Null
  Move-Item "$d/.git" "$d/.git-away"; New-Item -ItemType Directory "$d/.git" | Out-Null; Put "$d/.git/HEAD" "gitdir: /nonexistent`n"
  $r = UpY $d 'y'
  Check 'rust-only: a .git that git cannot use keeps the file as uncommitted' (($r.Out -cnotmatch 'removed') -and (Test-Path "$d/deny.toml"))
  function GitGo { $g = NewRepo; BaseInstall $g; SetStack $g 'Go'; Age $g .claude/agents/developer.md 'old dev'; G $g @('add', '-A') | Out-Null; G $g @('commit', '-qm', 'installed') | Out-Null; $g }
  function Diffed($g, $f, $n0) { $l = @(G $g @('diff', '--name-only', "--diff-filter=$f", $n0, 'HEAD') | ForEach-Object { "$_" }); [Array]::Sort($l, [StringComparer]::Ordinal); $l -join '|' }
  function InHead($g, $rel) { G $g @('cat-file', '-e', "HEAD:$rel") | Out-Null; $LASTEXITCODE -eq 0 }
  $d = GitGo; $n0 = Head $d; $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' }
  Check 'rust-only: y then y commits the removal, so HEAD lacks the three files' ((Gone $d) -and (@($RustOnlyRels | Where-Object { InHead $d $_ }).Count -eq 0) -and ($r.Out -cmatch '(?m)^Committed '))
  Check 'rust-only: the commits delete exactly the three removed paths and change only the two other upgraded paths' ((Diffed $d 'D' $n0) -ceq '.github/workflows/ci.yml|deny.toml|rust-toolchain.toml' -and (Diffed $d 'M' $n0) -ceq '.claude/agents/developer.md|.claude/harness-base/manifest.sha256')
  Check 'rust-only: nothing is left staged and only untracked files remain after the commit' (Clean $d)
  $d = GitGo; G $d @('rm', '-q', '--cached', 'deny.toml') | Out-Null; G $d @('commit', '-qm', 'untrack') | Out-Null; $n0 = Head $d; $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' }
  Check 'rust-only: removing an untracked file does not break the commit and the file stays out of it' ((-not (Test-Path "$d/deny.toml")) -and ($r.Out -cmatch '(?m)^Committed ') -and ((Diffed $d 'D' $n0) -ceq '.github/workflows/ci.yml|rust-toolchain.toml') -and ((Diffed $d 'M' $n0) -cnotmatch 'deny\.toml'))
  $d = GitGo; $n0 = Head $d; $r = UpY $d 'y'
  Check 'rust-only: with no-commit the removal happens and nothing is staged or committed' ((Gone $d) -and ((Head $d) -ceq $n0) -and ((Staged $d).Count -eq 0))
  $undoHook = "#!/bin/sh`n[ `"`$(git rev-list --count HEAD)`" -gt 3 ] && [ ! -e `"`$(git rev-parse --git-path ran)`" ] || exit 0`n: > `"`$(git rev-parse --git-path ran)`"`ngit checkout -q HEAD~1 -- deny.toml && git commit -q --amend --no-edit`nexit 0`n"
  $d = GitGo; New-Item -ItemType Directory -Force "$d/.git/hooks" | Out-Null
  Put "$d/.git/hooks/post-commit" $undoHook
  & chmod +x "$d/.git/hooks/post-commit"
  $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' }
  Check 'rust-only: a hook that brings a removed file back into HEAD is reported, not claimed as done' (($r.Out -cmatch 'no longer there') -and ($r.Out -cmatch 'The removed files are only in the backup, ') -and ($r.Out -cnotmatch '(?m)^Committed '))
  $sh = NewDir; Put "$sh/git" "#!/bin/sh`ncase `" `$* `" in *`" ls-files `"*) [ -e `"`$2/deny.toml`" ] || printf 'k = ghp_abcdefghijklmnopqrstuvwxyz0123456789AB\n' > `"`$2/deny.toml`" ;; esac`nexec `"`$REAL_GIT`" `"`$@`"`n"; & chmod +x "$sh/git"
  $d = GitGo; $n0 = Head $d; $oldPath = $env:PATH; $env:PATH = "$sh$([IO.Path]::PathSeparator)$oldPath"; $env:REAL_GIT = $realGit
  try { $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' } } finally { $env:PATH = $oldPath; $env:REAL_GIT = $null }
  Check 'rust-only: a removed path that reappears with a secret before the commit is caught by the secret check' (($r.Out -cmatch 'deny\.toml looks like it holds a secret') -and ($r.Out -cnotmatch '(?m)^Committed ') -and ((Head $d) -ceq $n0))
  $d = GitGo; $amp = "$d&x"; Move-Item $d $amp; $d = $amp; New-Item -ItemType Directory -Force "$d/.git/hooks" | Out-Null
  Put "$d/.git/hooks/post-commit" $undoHook; & chmod +x "$d/.git/hooks/post-commit"
  $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' }
  Check 'rust-only: an ampersand in the target path is printed as written in the hook message' ($r.Out.Contains("only in the backup, $d/.harness-backup/"))
  $oldSeed = $env:PROP_SEED; $sd = 7
  try {
    $env:PROP_SEED = "$sd"; $s1 = (SeedRng 1).Next(); $s2 = (SeedRng 2).Next(); $ref = (New-Object System.Random $sd).Next()
    $env:PROP_SEED = $null; $u1 = (SeedRng 5).Next(); $u2 = (SeedRng 5).Next()
  } finally { $env:PROP_SEED = $oldSeed }
  Check 'seed: PROP_SEED overrides the default and replays the same sequence' (($s1 -eq $s2) -and ($s1 -eq $ref))
  Check 'seed: without PROP_SEED the default seed gives the same sequence each time' ($u1 -eq $u2)
  $rng2 = SeedRng 20260113; $bad = 0; $ntr = 0
  for ($n = 0; $n -lt 12; $n++) {
    $d = GitGo; $want = @('.claude/agents/developer.md', '.claude/harness-base/manifest.sha256'); $anyTr = $false
    foreach ($f in $RustOnlyRels) {
      $tr = $rng2.Next(2); $pr = $rng2.Next(2)
      if ($tr -eq 0) { G $d @('rm', '-q', '--cached', $f) | Out-Null }
      if ($pr -eq 0) { Remove-Item -LiteralPath "$d/$f" }
      if ($tr -eq 0) { G $d @('commit', '-qm', "untrack $f") | Out-Null }
      if (($tr -eq 1) -and ($pr -eq 1)) { $want += $f; $anyTr = $true }
    }
    $n0 = Head $d; $r = Up $d @{ RemoveAnswer = 'y'; CommitAnswer = 'y' }
    $got = @(G $d @('diff', '--name-only', $n0, 'HEAD') | ForEach-Object { "$_" }); [Array]::Sort($got, [StringComparer]::Ordinal); [Array]::Sort($want, [StringComparer]::Ordinal)
    if ((($got -join '|') -cne ($want -join '|')) -or ((Staged $d).Count -ne 0)) { $bad++ }
    if ($anyTr) { $ntr++ }
  }
  Check 'rust-only: property: the commits hold exactly the written paths plus the tracked removed paths and nothing is left staged (12 seeded cases)' (($bad -eq 0) -and ($ntr -gt 3))
} else { Skip 'rust-only offer git checks (git not found)' }
$logInst = PatchInst 'try { $rc = Invoke-PinnedSh $rel $bkf }' 'if (-not ((IsPlain $bkf) -and ((Get-Sha $bkf) -ceq (Get-Sha (Join-Path $Target $rel))))) { [IO.File]::AppendAllText($env:RMLOG, "$rel`n") }; try { $rc = Invoke-PinnedSh $rel $bkf }'
$rng = SeedRng 20260112; $answers = @('y', 'yes', 'YES', ' Y ', 'n', 'no', '', 'maybe', 'y es', 'yess'); $yesn = @(1, 1, 1, 1, 0, 0, 0, 0, 0, 0)
$bad = 0; $viol = 0; $nyes = 0; $nno = 0; $env:RMLOG = Join-Path (NewDir) 'rmlog'
for ($n = 0; $n -lt 30; $n++) {
  $d = GoStack; $ai = $rng.Next($answers.Count); $st = @(); $sha = @(); Put "$d/other.txt" "other`n"
  foreach ($f in $RustOnlyRels) {
    $k = $rng.Next(4); if ((-not $canLink) -and ($k -eq 2)) { $k = 0 }
    switch ($k) {
      0 { $st += 'unchanged' }
      1 { $st += 'changed'; Put "$d/$f" "mine $($rng.Next())`n" }
      2 { $st += 'link'; Remove-Item "$d/$f"; Link "$d/$f" "$d/other.txt" }
      3 { $st += 'missing'; Remove-Item "$d/$f" }
    }
    $sha += $(if ($st[-1] -in 'unchanged', 'changed') { Sha "$d/$f" } else { '' })
  }
  [IO.File]::WriteAllText($env:RMLOG, ''); $r = UpY $d $answers[$ai] $logInst; $B = BackupOf $d
  if ((Get-Item -LiteralPath $env:RMLOG).Length -gt 0) { $viol++ }
  if ($yesn[$ai] -eq 1) { $nyes++ } else { $nno++ }
  for ($i = 0; $i -lt 3; $i++) {
    $f = $RustOnlyRels[$i]; $here = Test-Path -LiteralPath "$d/$f"
    if (($yesn[$ai] -eq 1) -and ($st[$i] -ceq 'unchanged')) { if ($here -or ((Sha "$B/$f") -cne $sha[$i])) { $bad++ } }
    elseif ($st[$i] -ceq 'link') { if (-not (IsLinkT "$d/$f")) { $bad++ } }
    elseif ($st[$i] -ceq 'missing') { if ($here) { $bad++ } }
    elseif ((-not $here) -or ((Sha "$d/$f") -cne $sha[$i])) { $bad++ }
  }
}
$env:RMLOG = $null
Check 'rust-only: property: no removal without a yes, a yes removes exactly the unchanged files, changed and link files stay, each removed file is byte-equal in the backup (30 seeded cases)' (($bad -eq 0) -and ($nyes -gt 5) -and ($nno -gt 5))
Check 'rust-only: property: a removal happens only after its backup copy exists and equals it (30 seeded cases)' ($viol -eq 0)
}
if ($OnWin) {
  $d = GoStack; $r = UpY $d 'y'
  Check 'windows: a yes answer keeps all three Rust-only files with the Windows reason and asks no question' ((RoCount $d) -eq 3 -and (Cnt $r.Out 'kept [^\n]* \(Rust only, not removed on Windows\)') -eq 3 -and ($r.Out -cnotmatch 'Remove these') -and -not (Test-Path "$d/.harness-backup"))
  foreach ($m in [regex]::Matches($rmChecks.ToString(), 'Check [''"]([^''"]+)[''"]')) {
    $nm = $m.Groups[1].Value; $names = @($nm)
    if ($nm.Contains('[$a]')) { $vals = if ($nm.Contains('removes all')) { $yesAns } else { $noAns }; $names = @($vals | ForEach-Object { $nm.Replace('$a', $_) }) }
    foreach ($x in $names) { Skip "$x (Rust-only files are not removed on Windows)" }
  }
} else { . $rmChecks }
. (ImportFn 'Test-RustStack', 'Test-RustOnly')
$rng = SeedRng 20260101
$edges = @('', 'a', 'Z', '7', '_', ' ', '/', '+', '-', '(', '.', ', ', ' no ')
function Oracle([string]$s) {
  $l = $s.ToLowerInvariant(); $i = 0
  while (($i = $l.IndexOf('rust', $i, [StringComparison]::Ordinal)) -ge 0) {
    $b = ($i -eq 0) -or ($l[$i - 1] -notmatch '[a-z0-9_]'); $e = ($i + 4 -ge $l.Length) -or ($l[$i + 4] -notmatch '[a-z0-9_]')
    if ($b -and $e) { return $true }
    $i++
  }
  $false
}
function MkCase {
  $w = ''
  for ($i = 0; $i -lt 4; $i++) { $c = 'rust'[$i]; if ($rng.Next(2)) { $c = [char]::ToUpperInvariant($c) }; $w += $c }
  if ($rng.Next(5) -eq 0) { $w = $w.Substring(0, $rng.Next(3) + 1) + 'x' + $w.Substring(2) }
  $edges[$rng.Next($edges.Count)] + $w + $edges[$rng.Next($edges.Count)]
}
$bad = 0; $nrust = 0
for ($n = 0; $n -lt 200; $n++) {
  $s = MkCase; $want = Oracle $s
  if ((Test-RustStack $s) -ne $want) { $bad++; "  mismatch: [$s] want=$want" }
  if ($want) { $nrust++ }
}
Check 'rust-only: the Rust stack check agrees with the whole-word any-case rule on 200 seeded cases' (($bad -eq 0) -and ($nrust -gt 20) -and ($nrust -lt 180))
Check 'rust-only: the Rust-only path check is true for exactly the three paths' ((@($RustOnlyRels | Where-Object { Test-RustOnly $_ }).Count -eq 3) -and (@('Deny.toml', './deny.toml', 'deny.toml/', 'deny.toml ', '.github/workflows/ci.yaml', 'github/workflows/ci.yml', '' | Where-Object { Test-RustOnly $_ }).Count -eq 0))
$bad = 0
for ($n = 0; $n -lt 12; $n++) {
  $s = MkCase; $d = Stk $s
  if ((RoCount $d) -ne $(if (Oracle $s) { 3 } else { 0 })) { $bad++ }
}
Check 'rust-only: the copy writes a Rust-only path only when the stack is Rust, on 12 generated stacks' ($bad -eq 0)
. (ImportFn 'StripCtl', 'StripCtlNl', 'Ask')
$bound = @{}; $rngA = SeedRng 20260218; $pool = @(0, 1, 9, 10, 13, 27, 31, 127, 128, 133, 159, 0x202A, 0x202E, 0x2066, 0x2069, 32, 65, 122, 126, 160, 233, 0x2065, 0x202F, 0x206A, 0x65E5)
$bad = 0; $nstrip = 0; $nkeep = 0
for ($n = 0; $n -lt 60; $n++) {
  $cs = @(1..($rngA.Next(1, 13)) | ForEach-Object { [char]$pool[$rngA.Next($pool.Count)] }); $in = -join $cs
  $want = -join @($cs | Where-Object { -not (Removed ([int]$_)) })
  $bound['K'] = $in; $got = Ask 'K' 'L' 'D'
  if ($got -cne $want) { $bad++ }
  if ($want.Length -lt $in.Length) { $nstrip++ } else { $nkeep++ }
}
Check 'ask: property: the answer holds no control, C1 or bidi character and keeps every other character in order (60 seeded cases)' (($bad -eq 0) -and ($nstrip -gt 5) -and ($nkeep -gt 0))
$bound['K'] = "a`nb`r`n" + [char]0x202E + 'c'; Check 'ask: a newline is removed from an answer' ((Ask 'K' 'L' 'D') -ceq 'abc')
. (ImportFn 'Get-RustOnlyClass', 'Exists', 'IsLink', 'ParentIsLink', 'Get-MfHash', 'IsPlain', 'Get-Sha', 'Get-BytesSha')
$baseRel = '.claude/harness-base'; $basePresent = $true
$Target = NewDir; $Src = NewDir; New-Item -ItemType Directory "$Target/$baseRel" | Out-Null
$rng = SeedRng 20260102
function RoCls { $script:mf = $null; Get-RustOnlyClass 'f' }
function Rnd { $b = New-Object byte[] ($rng.Next(1, 41)); $rng.NextBytes($b); , $b }
$bad = 0; $nun = 0; $nch = 0
for ($n = 0; $n -lt 60; $n++) {
  $t = Rnd; [IO.File]::WriteAllBytes("$Src/f", $t); [IO.File]::WriteAllBytes("$Target/f", $t)
  Put "$Target/$baseRel/manifest.sha256" ((Sha "$Src/f") + "  f`n")
  if ((RoCls) -ne 'unchanged') { $bad++ }
  Put "$Target/$baseRel/manifest.sha256" ((ShaText "other $n") + "  f`n")
  if ((RoCls) -ne 'unchanged') { $bad++ }
  Put "$Target/$baseRel/manifest.sha256" ((Sha "$Src/f") + "  f`n")
  switch ($rng.Next(3)) {
    0 { [IO.File]::WriteAllBytes("$Target/f", [byte[]]($t + [byte]120)) }
    1 { [IO.File]::WriteAllBytes("$Src/f", [Text.Encoding]::ASCII.GetBytes('new template')); if ((RoCls) -ne 'unchanged') { $bad++ }; [IO.File]::WriteAllBytes("$Target/f", [byte[]]($t + [byte]121)) }
    2 { $u = [byte[]]$t.Clone(); $i = $rng.Next($u.Length); $u[$i] = [byte](($u[$i] + 1) % 256); [IO.File]::WriteAllBytes("$Target/f", $u) }
  }
  if ((RoCls) -ceq 'changed') { $nch++ } else { $bad++ }
  Put "$Target/$baseRel/manifest.sha256" ((Sha "$Target/f") + "  f`n")
  if ((RoCls) -ceq 'unchanged') { $nun++ } else { $bad++ }
  if ($canLink) { Remove-Item "$Target/f"; New-Item -ItemType SymbolicLink -Path "$Target/f" -Target "$Src/f" | Out-Null; if ((RoCls) -ne 'link') { $bad++ } }
  Remove-Item "$Target/f" -Force
}
Check "rust-only: property: unchanged only on the template hash or the base hash, any one-byte change is changed, a link is never read (60 seeded cases)" (($bad -eq 0) -and ($nch -eq 60) -and ($nun -eq 60))
$v7 = 'QuestionQuestion', 'QuestionQuestionEquals', 'QuestionMark', 'QuestionDot', 'QuestionLBracket', 'AndAnd', 'OrOr'
Check 'rust-only: the installer uses no newer-shell-only syntax' (@($tokens | Where-Object { $v7 -contains $_.Kind.ToString() }).Count -eq 0)

$onWindows = $OnWin; $ord = [StringComparison]::Ordinal
. (ImportFn @('Get-PhysicalPath', 'Test-GitRefused', 'Set-GitRefusal', 'StripCtl', 'StripCtlNl'))
function PhysOf($p) { $x = Get-PhysicalPath $p; if ($x) { $x } else { 'REFUSED' } }
function BashPhysOf($p) { $o = & bash -c 'o=$(cd -P -- "$1" 2>/dev/null && pwd && echo x) || { echo REFUSED; exit; }; printf "%s" "${o%?x}"' _ $p 2>$null; (@($o) -join "`n") }
function RefusalFor($t) { & { $Target = $t; function Test-InWorkTree { $false }; $script:gitRefusal = ''; [pscustomobject]@{ Refused = (Test-GitRefused); Text = $script:gitRefusal } } }
function LinkChains($base) {
  foreach ($pre in 'c', 'h') {
    $len = if ($pre -eq 'c') { 30 } else { 45 }
    for ($i = 0; $i -lt $len; $i++) { New-Item -ItemType SymbolicLink -Path "$base/$pre$i" -Target "$pre$($i + 1)" | Out-Null }
    New-Item -ItemType SymbolicLink -Path "$base/$pre$len" -Target "x" | Out-Null
  }
}
if ($canLink -and -not $OnWin) {
  $r0 = (Get-Item -LiteralPath (NewDir)).FullName; New-Item -ItemType Directory "$r0/x" | Out-Null
  New-Item -ItemType SymbolicLink -Path "$r0/lp1" -Target 'lp2' | Out-Null; New-Item -ItemType SymbolicLink -Path "$r0/lp2" -Target 'lp1' | Out-Null
  LinkChains $r0
  Check 'physical path: a link loop is refused, not returned as the logical path' ($null -eq (Get-PhysicalPath "$r0/lp1"))
  Check 'physical path: a chain of 46 links is refused, a chain of 31 resolves' (($null -eq (Get-PhysicalPath "$r0/h0")) -and ((Get-PhysicalPath "$r0/c0") -ceq "$r0/x"))
}
if (-not $OnWin) {
  $isRoot = "$(& id -u)".Trim() -eq '0'
  if ($isRoot -and -not $env:CI) { "skip unreadable-parent checks (root reads every folder; run as a normal user, CI does)" }
  else {
    $r0 = (Get-Item -LiteralPath (NewDir)).FullName; $par = "$r0/par$([char]27)[31m$([char]10)"; $t = "$par/pkg"; New-Item -ItemType Directory $t | Out-Null
    & chmod 000 -- $par
    try { $rf = RefusalFor $t; $pp = PhysOf $t } finally { & chmod 755 -- $par }
    Check 'physical path: a folder below an unreadable parent is refused (needs a non-root user, so CI must not run as root)' ((-not $isRoot) -and ($pp -ceq 'REFUSED'))
    Check 'git: an unreadable parent is refused with its own message, not as a .git, and without control characters' ($rf.Refused -and ($rf.Text -match 'could not resolve the physical path of ') -and ($rf.Text -notmatch 'has a \.git') -and -not $rf.Text.Contains([string][char]27) -and -not $rf.Text.Contains("`n"))
  }
  $rngP = SeedRng 20260402; $r0 = (Get-Item -LiteralPath (NewDir)).FullName; $bad = 0; $nref = 0; $nok = 0
  New-Item -ItemType Directory "$r0/x", "$r0/y" | Out-Null
  foreach ($d in $r0, "$r0/x", "$r0/y") { foreach ($l in @(@('top', $r0), @('up', '..'), @('self', '.'))) { New-Item -ItemType SymbolicLink -Path "$d/$($l[0])" -Target $l[1] | Out-Null } }
  foreach ($l in @(@("$r0/sib", 'x'), @("$r0/x/sib", '../y'), @("$r0/y/sib", '../x'), @("$r0/lp1", 'lp2'), @("$r0/lp2", 'lp1'))) { New-Item -ItemType SymbolicLink -Path $l[0] -Target $l[1] | Out-Null }
  LinkChains $r0
  $pool = 'x', 'y', 'top', 'up', 'self', 'sib', 'lp1', 'c0', 'h0', '..', '.', 'nope'
  for ($n = 0; $n -lt 60; $n++) {
    $p = $r0; foreach ($k in 1..($rngP.Next(6) + 1)) { $p += '/' + $pool[$rngP.Next($pool.Count)] }
    $a = PhysOf $p; $b = BashPhysOf $p
    if ($a -cne $b) { $bad++; "mismatch for $p : powershell [$a] bash [$b]" }
    if ($a -ceq 'REFUSED') { $nref++ } else { $nok++ }
  }
  Check "physical path: property: the same seeded paths give the same answer in bash and PowerShell, refused or the same folder (60 seeded cases, $nref refused, $nok accepted)" (($bad -eq 0) -and ($nref -gt 5) -and ($nok -gt 5))
}

$secretNet = (Get-Content -LiteralPath (Join-Path $Root 'scripts/secret-patterns.txt') | Where-Object { $_ -and -not $_.StartsWith('#') }) -join '|'
$verdicts = @(Get-Content -LiteralPath (Join-Path $Root 'tests/fixtures/secret-verdicts.txt') | Where-Object { $_ -cmatch '^[01]\t' })
$disagree = @($verdicts | Where-Object { ([regex]::IsMatch($_.Substring(2), $secretNet)) -ne ($_[0] -eq '1') })
Check "the shared secret patterns give .NET the recorded verdict for every seeded string ($($verdicts.Count) strings)" (($verdicts.Count -gt 50) -and ($disagree.Count -eq 0))

"$script:pass passed, $script:fail failed"
if ($script:fail -gt 0) { exit 1 }
