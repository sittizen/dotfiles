---
description: Document the changes introduced in current branch.
---

Update CHANGELOG.md against the current branch, documenting introduced changes.

Looking at git diffs and logs for the current branch create or update a section
titled `Unreleased`, keep the existing entries in that section and add only what
is missing to briefly describe current branch changes.

Use the Keep a Changelog format, writing concise bullet entries:
```markdown
### Added
  - < new features implemented in this branch >
### Changed
  - < changes in functionalities existing before this branch >
### Fixed
  - < any bug or security fix >
```

Avoid implementation details, stay concise and describe the added functionalities
or solved problems.

Do not modify other files, do not change branches, do not run tests, do not
delegate to other agents.
Read-only Git commands and file reads are allowed; if a source is not accessible,
state the limitation.
