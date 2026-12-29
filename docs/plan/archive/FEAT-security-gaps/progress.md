| Task | Status | Turn | Verdicts |
|---|---|---|---|
| FEAT-security-gaps-T1 | done | 2 | base: 1b7370f118c741a3f4053ca3bae443530309cc9b, head: e057709d3577344387d75b2ebf844a06342408f7, code: PASS, sec: CHANGES, owner accepted FEAT-security-gaps-T1-sec-1, 29/12/2026, deferred: 3, closed: code-1@2f, sec-1@2a, sec-2@2f, sec-3@2f, sec-4@1d, sec-5@1d, sec-6@1d, msg: "Accept the secret scan" |
| FEAT-security-gaps-T2 | done | 2 | base: 13bcec80368251980a9d2b211d71b92b5e6ff276, head: 22f5c8b801ce95d2b97f992925e726e5d3b55281, code: PASS, sec: CHANGES, owner accepted FEAT-security-gaps-T2-sec-2, FEAT-security-gaps-T2-sec-3, FEAT-security-gaps-T2-sec-4, FEAT-security-gaps-T2-sec-5, FEAT-security-gaps-T2-sec-6, FEAT-security-gaps-T2-sec-7, FEAT-security-gaps-T2-sec-8, FEAT-security-gaps-T2-sec-9, FEAT-security-gaps-T2-sec-10, 29/12/2026, deferred: 3, closed: code-1@2f, code-2@2f, sec-1@2f, sec-2@2a, sec-3@2a, sec-4@2a, sec-5@2a, sec-6@2a, sec-7@2a, sec-8@2a, sec-9@2a, sec-10@2a, sec-11@1d, sec-12@1d, sec-13@1d, msg: "Accept the upgrade and checks" |
| FEAT-security-gaps-T3 | done | 2 | base: 44135523bba2d8bea33eea79b799e00d9485b943, head: cc887316c6d7272ec586b04c658cd5099f2a280d, code: PASS, sec: CHANGES, owner accepted FEAT-security-gaps-T3-sec-2, FEAT-security-gaps-T3-sec-3, 29/12/2026, deferred: 2, closed: code-1@2f, code-2@1d, sec-1@2f, sec-2@2a, sec-3@2a, sec-4@1d, msg: "Accept the upgrade and checks" |
| FEAT-security-gaps-T4 | done | 2 | base: 3544a38277245f1fc32636c485777d5e201c1b94, head: 246c50d6cc0e917a9a5fbce4e56e0e16477c35ca, code: PASS, sec: PASS, manual check on the owner's Mac, reviewed with SG1-fix1, deferred: 0, closed: none |
| FEAT-security-gaps-SG1-fix1 | done | 2 | base: ab5d0895c1e3168f80509eede1a102d8e658baf2, head: 246c50d6cc0e917a9a5fbce4e56e0e16477c35ca, code: PASS, sec: PASS, cause: FEAT-security-gaps-T1, deferred: 1, closed: code-1@1d, sec-1@2f |
| slice SG1 | accepted, justicar skipped | 29/12/2026 | msg: "Accept both, skip scoring" |
| slice SG2 | accepted, justicar skipped | 29/12/2026 | msg: "Accept both, skip scoring" |

overlap FEAT-yagni go ahead, 29/12/2026: "Go ahead, #251 merges first"
overlap FEAT-tidy go ahead, 29/12/2026: "Go ahead, #251 merges first"
overlap FEAT-close go ahead, 29/12/2026: "Go ahead, #251 merges first"
overlap FEAT-close go ahead, 29/12/2026: "Go ahead of both"
overlap FEAT-tidy go ahead, 29/12/2026: "Go ahead of both"

AC-5 and AC-6 still need a CI run in armature-monitor. GitHub refuses to start its jobs because of the account's billing (29/12/2026).

Shortened test file tests/ci_test.sh accepted by owner, 29/12/2026: "Accept tests/ci_test.sh"
