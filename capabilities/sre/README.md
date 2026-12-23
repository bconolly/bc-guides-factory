# sre

A report on a project's harness records, run on demand. It needs no credentials, network or model. Nothing is installed into the project. In this version no records are read yet, so every source reads "not measured".

```bash
capabilities/cap.sh run sre --project ../app [-- --out DIR --previous FILE]
```

The report (`report.md` and `report.json`) goes to `~/.armature-sre/runs/<project>-<path hash>/<date-time>/`, or to `--out`, which must be empty and outside the project. Each run is compared with the newest earlier run in the default folder, or with `--previous`. A run written with `--out` is not found by later runs.

Exit 0 means written, 1 written but a source could not be read (marked INCOMPLETE), 2 refused with nothing written.
