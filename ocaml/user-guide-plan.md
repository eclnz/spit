# D15 user guide

Update only the user guide for the current executable. Architecture documentation is excluded at the user's request while its design is being refined.

- [x] (`3d6ee865`) Replace old language examples with concise D15 examples covering artifact descriptions, operations, selections, composites, paths, recipes and reviews.
- [x] (`3d6ee865`) Base the walkthrough on the retained weather references and document only supported planning commands.
- [x] (`3d6ee865`) Check every guide code example against the executable, run the starter and weather workflow, validate links and build the site strictly.
- [x] Commit the guide and record the checked revision: `3d6ee865`. Leave architecture pages unchanged.

Validation: all 32 guide language blocks checked against the native executable, including an expected coverage rejection. The starter produces its documented five-job results; weather v1, v3 and v4 run and reuse outputs in temporary copies. Runner inspection and selection commands pass. All six retained reference checks, rendered local links/anchors, strict site build, Messie and diff checks pass. Installation commands were inspected against build/package configuration, not reinstalled. Compiler and runner source are unchanged; their previously completed suites apply. Architecture files are unchanged.
