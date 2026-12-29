# Harness changes: FEAT-quick-wins

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | QW1 | FEAT-quick-wins-T1 | install.sh | changed | Both text filters also remove C1 controls and bidi overrides, until none is left. The missing-folder message, the command to run again and the project name offered at the prompt no longer print them. | AC-1, AC-2 |
| 29/12 | QW1 | FEAT-quick-wins-T1 | tests/install_test.sh | changed | Adds tests and a property for the two filters and the paths through the installer. Two existing checks now expect these characters to be removed too. No check is removed. | AC-1, AC-2 |
