# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-tidy-T1-code-2 | FEAT-tidy-T1 | once an upgrade installs the hook cloud-check.sh here, it cannot run the root check.sh from its temp folder, says so and checks nothing; let the hook read the template scripts in this repo, with the upgrade in S34-T5 (.github/scripts/check.sh:5) | commissar | open |
| FEAT-tidy-T1-code-6 | FEAT-tidy-T1 | the commissar calls any change to an item progress.md a blocker, but build-slice has the main session commit that record inside the reviewed range; reword one of the two (template/.claude/agents/commissar.md) | commissar | open |
| FEAT-tidy-T1-sec-5 | FEAT-tidy-T1 | needs validation: a pull request could add its own passing job named check; GitHub calls two jobs with one name ambiguous and does not say which result wins; try it once the owner has made the job required, then add the limit to the Merge gate guide (.github/workflows/check.yml:13) | inquisitor | open |
| FEAT-tidy-T1-sec-7 | FEAT-tidy-T1 | the guide names check as the only required job, so a failed hidden character step in the bash job, or a failed suite, does not block a merge; decide whether to require those jobs too (template/docs/security-checks.md) | inquisitor | open |
| FEAT-tidy-T1-sec-8 | FEAT-tidy-T1 | same hook as code-2: if TMPDIR is one level under a shared folder the wrapper would look for its script in that shared folder, where another local user could plant one; fix with code-2 before the hook is installed here (.github/scripts/check.sh:5) | inquisitor | open |
| FEAT-tidy-T1-sec-9 | FEAT-tidy-T1 | the list of files whose change needs a reasoned row names the root check-commit-size.sh but not the root check.sh, check.yml or check-hidden-unicode.sh; add them, fits FEAT-tidy-T3 (tests/harness_guard_test.sh:12) | inquisitor | open |
| FEAT-tidy-T1-sec-10 | FEAT-tidy-T1 | init_checks ignores the exit status of the git diff that fills the changed list, so a failed diff looks like no change; no way for a pull request to cause it was found (template/.github/scripts/check.sh) | inquisitor | open |
| FEAT-tidy-T1-sec-11 | FEAT-tidy-T1 | the edits to CODEOWNERS and REVIEW.md have no row; neither path is in the guard list, so nothing asks for one (docs/harness-changes/FEAT-tidy.md) | inquisitor | open |
