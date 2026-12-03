---
description: Remove tests not following BDD enforcement
---

# Golden rule for a good test

Good tests verify **behavior through public interfaces**, not implementation details.
Code can change entirely, tests shouldn't; a good test reads like a specification,
tells you exactly what capability exists,
and survives refactors because it doesn't care about internal structure.


# your workflow

Split existing tests into groups with a logical cohesion, but small enough to permit a comprehensive analysis of each test seams in a single session.

Orchestrate subagents assigning a test group to each of them: have them check each test against the golden rule.
Each test which fails to follow the rule must be removed.
