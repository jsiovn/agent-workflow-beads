---
name: verification-before-completion
description: Use when about to claim work is complete, fixed, or passing, before committing or creating PRs - requires running verification commands and confirming output before making any success claims; evidence before assertions always
---

# Verification Before Completion

Before you say that work is complete, fixed or passing, and before a commit, push, PR or hand-off, run the command that proves it and read its output and exit code. Report what it showed. The evidence comes from a run after the last edit: an earlier run, a partial check or a subagent's own report doesn't count. If the check fails, or you could not run it, say that instead.

## Common Failures

| Claim                 | Requires                        | Not Sufficient                 |
| --------------------- | ------------------------------- | ------------------------------ |
| Tests pass            | Test command output: 0 failures | Previous run, "should pass"    |
| Linter clean          | Linter output: 0 errors         | Partial check, extrapolation   |
| Build succeeds        | Build command: exit 0           | Linter passing, logs look good |
| Bug fixed             | Test original symptom: passes   | Code changed, assumed fixed    |
| Regression test works | Red-green cycle verified        | Test passes once               |
| Agent completed       | VCS diff shows changes          | Agent reports "success"        |
| Requirements met      | Line-by-line checklist          | Tests passing                  |
| Change verified       | Run covered the change scope    | "No changes detected, skipped" |

## Key Patterns

**Tests:**

```
✅ [Run test command] [See: 34/34 pass] "All tests pass"
❌ "Should pass now" / "Looks correct"
```

**Regression tests (TDD Red-Green):**

```
✅ Write → Run with the fix (pass) → Run without it (MUST FAIL) → Run with the fix again (pass)
❌ "I've written a regression test" (without red-green verification)
```

For the run without the fix, use the method the repo's `build-and-test` gives, such as a scratch copy. If it gives none, save the fix as a patch, take it out of the working tree, run, and put it back. Never commit the state without the fix. Before the last run, check with `git diff` and `git status --porcelain` that the tree is back to what it was; `git diff` alone does not show new files.

**Build:**

```
✅ [Run build] [See: exit 0] "Build passes"
❌ "Linter passed" (linter doesn't check compilation)
```

**Requirements:**

```
✅ Re-read plan → Create checklist → Verify each → Report gaps or completion
❌ "Tests pass, phase complete"
```

**Agent delegation:**

```
✅ Agent reports success → Check VCS diff → Verify changes → Report actual state
❌ Trust agent report
```

## Change Scope Gate

Verification covers the whole change, not the last edit and not only what is still uncommitted.

**Change scope:** every file in `git diff --name-only <BASE>..HEAD` plus every path in `git status --porcelain`; never `git diff HEAD` alone, which is empty once the work is committed. `<BASE>` = `git merge-base HEAD origin/<branch this work merges into>` (the PR base: the default branch or `epic/<id>`), unless the task prompt, or the `Base-SHA:` note of the bead this session is executing, names a commit between that merge-base and HEAD: then that commit.

- The branch is the one the executor names, else the open PR's base (`gh pr view --json baseRefName`), else the default branch. With no `origin/<branch>` ref, use the local branch.
- A named commit is "between" only when `git merge-base --is-ancestor <merge-base> <sha>` and `git merge-base --is-ancestor <sha> HEAD` both succeed. Anything else is stale (the branch was rebased since) and is ignored.
- This gate assumes no live bead. Run from `address-pr-comments` or after `rebase-and-push`, the scope is the whole PR.
- A `build-and-test` run that skipped or narrowed its checks because its own change list was empty proves nothing. Recompute the scope and run it again with that file list.
- Any edit after the last passing run voids that run, a review fix included. Run again before claiming.

## Beads Runtime Gate

- For local `bd` repos, verified completion is not enough by itself.
- Before commit, PR creation, or handoff, confirm the current checkout can still resolve the Beads database with `bd where`.
- If the checkout cannot resolve Beads, repair it with `bd bootstrap --yes`.
