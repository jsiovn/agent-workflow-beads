# Agent Workflow Beads

A scaffold that installs a consistent **planner → executor** workflow for **AI coding agents** into any repo — a shared set of skills, subagents, and [Beads](https://github.com/steveyegge/beads)-backed task tracking so that **Claude Code** (the primary AI) follows the same playbook in every project. **OpenCode** and **omp** read the same skills, and the whole-epic executor runs each bead in whichever of the three you use. You plan once, execute one bead per PR, and ship.

This repo runs nothing itself — it's developer tooling for AI coding agents, not a CI/CD or GitHub Actions "workflow." You install the `agent-workflow-beads` CLI once on your machine, then run one command per project to scaffold (or refresh) the workflow inside that project.

> **Inspired by** [obra/superpowers](https://github.com/obra/superpowers) — the execution-quality skills are curated copies adapted to a Beads-native flow — and [Beads](https://github.com/steveyegge/beads), which backs all task tracking. Several executor-chain ideas (evidence-carrying review, decision trails, plan shape by task kind, lesson beads) are adapted from [pstack](https://github.com/cursor/plugins/tree/main/pstack). See [ATTRIBUTION.md](ATTRIBUTION.md).

---

## Preinstall

You need these machine-wide tools before bootstrapping any project:

| Tool       | What for                                  | Verify             |
| ---------- | ----------------------------------------- | ------------------ |
| Node.js ≥18 | Runs the `agent-workflow-beads` CLI (via `npm`) | `node --version`   |
| `bd`       | Beads CLI (issue tracking)                | `bd version`       |
| `dolt`     | Storage backend used by `bd`              | `dolt version`     |

`git` is also required (you almost certainly already have it). Per-OS instructions for installing `bd` and `dolt` are in [docs/INSTALL.md](docs/INSTALL.md). The CLI itself is pure Node — there is no Python, bash, or PowerShell dependency, and it works the same on macOS, Linux, and Windows.

To verify the runtime tools are in place in one shot (after installing the CLI, below):

```bash
agent-workflow-beads check
```

---

## How to install

### 1. Install the CLI globally

```bash
npm install -g agent-workflow-beads
```

This puts a single cross-platform `agent-workflow-beads` command on your `PATH`. Upgrade later the same way you upgrade any global package (`npm install -g agent-workflow-beads@latest`); there is no checkout to keep in sync and no shell alias to maintain.

### 2. Bootstrap a project

Run this once per repo you want to use the workflow in:

```bash
# myprefix = Beads issue-ID tag for this repo (acme → acme-1, acme-2)
# Bootstrap: git init if needed → bd init + bd setup claude → scaffold Claude's .claude/ (skills + agents)
agent-workflow-beads bootstrap /path/to/your-repo myprefix

# Opt-in flags — also accepted by `update`, so you can adopt them later
# (and are auto-detected on later runs once the surface exists):
#   --with-screenshots   web/UI only: attach-web-screenshots skill + cleanup-screenshots.yml CI workflow
#   --with-web           web/UI only: responsive-layout-testing + prepare-android-chrome skills
#   --with-omp           the shared agents converted for omp (.omp/agents/)
#   --with-opencode      the shared agents converted for OpenCode (.opencode/agents/)
agent-workflow-beads bootstrap /path/to/your-repo myprefix --with-screenshots
agent-workflow-beads bootstrap /path/to/your-repo myprefix --with-omp --with-opencode
```

### 3. Refresh later

When this template gets updates, upgrade the CLI (`npm install -g agent-workflow-beads@latest`) and refresh any downstream repo with:

```bash
agent-workflow-beads update /path/to/your-repo
# add the omp / OpenCode agents later (kept current on every later update):
agent-workflow-beads update /path/to/your-repo --with-omp --with-opencode
```

`update` never overwrites your specialized `build-and-test`. If that skill predates the 1.5.0 change-scope rule, `update` creates one bead, "Upgrade build-and-test to the 1.5.0 stage-2 shape", to bring it up to date.

### 4. Another machine

Beads issues sync through the repo's own git remote once the first machine has run `bd dolt push` and pushed the config commit (see [docs/CROSS-MACHINE-SYNC.md](docs/CROSS-MACHINE-SYNC.md)). On every other machine:

```bash
git clone <repo-url> /path/to/your-repo
agent-workflow-beads join /path/to/your-repo
```

Run `join` before opening Claude Code in the clone. If you opened it first anyway, `join` still works: it resets the empty Dolt workspace that Claude Code's `bd prime` hook started.

For a guided walkthrough of a brand-new project, see [docs/SETUP-NEW-REPO.md](docs/SETUP-NEW-REPO.md).

---

## How to use skills and agents

Once a repo is bootstrapped, Claude Code sees two kinds of building blocks:

- **Skills** — runnable workflows. You invoke a skill by name (e.g. `plan-beads`, `executor-task`) and the model executes the whole workflow end-to-end.
- **Agents** — focused single-purpose roles (PM, architect, reviewer, …). You invoke an agent when you want that specific perspective on the current work.

### The two flows you'll run most often

**Planning** — turn an idea into Beads tasks:

```
plan-beads → brainstorming → (planner-research, optional) → beads-planner → validate-beads
```

**Execution** — pick up one bead, ship one PR:

```
executor-task                # default: PR into the default branch
executor-task-worktree       # same, in an isolated worktree (parallel-safe)
executor-epic-task           # bead belongs to an epic — PR into the epic branch
executor-epic-sequential <epic-id>   # run a WHOLE epic on one branch, fresh session per bead, one PR
executor-epic-sequential-worktree <epic-id>   # same, but in an isolated worktree (main tree untouched)
```

**Claude Code, OpenCode and omp.** All three read the skills from `.claude/skills/`. Invoke a skill with `/executor-task <bead-id>` in Claude Code, `/skill:executor-task <bead-id>` in omp, or by naming it in OpenCode ("run the executor-task skill for <bead-id>"). OpenCode and omp do not read `.claude/agents/`: scaffold with `--with-opencode` / `--with-omp` to install the shared agents converted for them (`.opencode/agents/`, `.omp/agents/`, generated from `agents/*.md` with each CLI's frontmatter and marked as generated; never edit the copies). Without the flags, the skills that dispatch an agent (`requesting-code-review`, `address-pr-comments`, `project-auditor`) have the CLI's general subagent read `.claude/agents/<name>.md` instead. On Windows, OpenCode's shell tool is PowerShell unless `"shell"` in `opencode.json` points at Git Bash (`"shell": "C:/Program Files/Git/bin/bash.exe"`); the epic skills need that POSIX shell.

**Who runs each bead of an epic.** `executor-epic-sequential*` take only the epic id and pick the worker themselves:

- **Inside [Herdr](https://herdr.dev):** the run opens a tab `<epic-id>-implementer` (cwd = the checkout or worktree) and asks you to start the agent you want there, with your own model, effort and flags (e.g. `claude --dangerously-skip-permissions`, `opencode --yolo`, `omp --yolo`), then to reply `done`. Every bead runs in that agent, cleared before each one, so you can watch it work. The tab stays open after the run and a later run of the same epic reuses it. There is no headless fallback inside Herdr (`run-bead-in-herdr`).
- **Outside Herdr:** a fresh headless process of the CLI you invoked the skill from, per bead, with permissions bypassed: `claude -p`, `opencode run` or `omp -p` (`run-bead-headless-claude`, `-opencode`, `-omp`).

Other useful skills you'll reach for:

- `address-pr-comments` — when a reviewer left comments on your PR
- `claude-review-loop` — when the PR is ready for the Claude bot review: it requests it, fixes the notes, repeats until the bot has none and hands the PR to human review
- `finishing-a-development-branch` — push and open the PR
- `audit-backlog-rules` — re-check the backlog after editing project rules
- `requesting-code-review` — get a review of the current change before merging

### Full skills catalog

<details>
<summary><b>Planning skills</b> — turn an idea into beads</summary>

| Skill                | What it does                                                                              | When to use                                                                          |
| -------------------- | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| `plan-beads`         | Full planner-only session: brainstorm → confirm → create beads → stop                     | You have a problem and want to convert it into Beads tasks                           |
| `brainstorming`      | Explores user intent, requirements, and design before any coding                          | Before any creative work — required by `plan-beads` and good as a standalone         |
| `planner-research`   | Resolves factual unknowns after brainstorming                                             | Only when uncertainty would weaken the plan                                          |
| `beads-planner`      | Turns a settled plan into Beads epics + tasks with explicit dependencies                  | After brainstorming/research, when ready to materialize the plan                     |
| `validate-beads`     | Quality-gates an epic (size, contracts, fresh-session safety)                             | After `beads-planner`, before claiming any of its beads for execution                |
| `writing-plans`      | Produces a per-bead execution plan with explicit `## Verification`                        | Inside an executor session, after a bead is claimed — never in a planner session     |
| `audit-backlog-rules`| Audits ready/blocked beads for drift after CLAUDE.md or AGENTS.md rules change            | Right after editing project rules / conventions                                      |

</details>

<details>
<summary><b>Execution skills</b> — one bead end-to-end</summary>

| Skill                           | What it does                                                                               | When to use                                                                            |
| ------------------------------- | ------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------- |
| `beads-claim`                   | Finds and claims a ready bead, reports its base commit, and re-enters a blocked or in-progress bead from its trail | Start of an executor session                                                           |
| `executor-task`                 | Full cycle for one bead on a fresh `feat/<bead-id>` branch off the default branch + opens a PR into it | One-bead-per-PR delivery rhythm                                                        |
| `executor-task-worktree`        | Same as `executor-task` but runs in an isolated git worktree                               | When you need to run multiple beads in parallel without branch interference            |
| `executor-epic-task`            | Same as `executor-task` but branches off (and PRs into) the bead's parent epic branch      | Epic delivered as one merge to the default branch; each child bead ships as its own PR into the epic |
| `executor-epic-task-worktree`   | Same as `executor-epic-task` but runs in an isolated git worktree                          | Epic flow + parallel beads + main tree must stay untouched                             |
| `executor-epic-sequential`      | Runs **every** ready bead of one epic sequentially on a single `epic/<epic-bead-id>` branch — each bead in a fresh worker session (a Herdr agent you start, or a headless run of your CLI); blocked beads are skipped; ends with one PR to the default branch | Deliver a whole epic unattended as one branch + one PR, instead of one bead at a time |
| `executor-epic-sequential-worktree` | Same as `executor-epic-sequential` but runs in a sibling git worktree (`../<repo>-epic-<epic-bead-id>`) and never touches the main checkout; leaves the worktree in place for the PR's follow-up | Deliver a whole epic unattended as one branch + one PR while the main tree keeps its in-flight work |
| `beads-close`                   | Writes the closeout note (outcome, verification evidence, decisions), closes the bead, creates follow-up and lesson beads | Final step of an executor cycle                                                        |

</details>

<details>
<summary><b>Helpers used during implementation</b></summary>

| Skill                            | What it does                                                                                  | When to use                                                              |
| -------------------------------- | --------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| `systematic-debugging`           | Structured root-cause investigation before proposing a fix                                    | Any bug, test failure, or unexpected behavior                            |
| `verification-before-completion` | Forces real verification commands before claiming "done"                                      | Before committing, opening a PR, or asserting success                    |
| `build-and-test`                 | Runs the literal `## Verification` section of the current execution plan                      | After implementing changes; specialize per repo in stage 2               |
| `run-bead-in-herdr`              | Inside Herdr: sets up the tab `<epic-id>-implementer`, waits for the agent you start there, then clears, prompts and waits on it per bead | Picked by `executor-epic-sequential*` when the driver runs inside Herdr |
| `run-bead-headless-claude`       | Runs one bead in a fresh `claude -p` (Opus 5.5, high effort, permissions bypassed)            | Picked by `executor-epic-sequential*` from Claude Code outside Herdr     |
| `run-bead-headless-opencode`     | Runs one bead in a fresh `opencode run --yolo` on OpenCode's default model                   | Picked by `executor-epic-sequential*` from OpenCode outside Herdr        |
| `run-bead-headless-omp`          | Runs one bead in a fresh `omp -p --yolo` on omp's default model                              | Picked by `executor-epic-sequential*` from omp outside Herdr             |

</details>

<details>
<summary><b>Code review & PR delivery</b></summary>

| Skill                            | What it does                                                                          | When to use                                                                  |
| -------------------------------- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| `requesting-code-review`         | Dispatches the `code-reviewer` subagent on the whole change (`<BASE>..HEAD`) and runs the fix loop: prove, fix, re-verify, one re-review | Once per bead, after verification; before merging                            |
| `address-pr-comments`            | Pulls unresolved PR threads from trusted authors → fixes via `pr-comment-fixer` → checks its footprint → verifies → push → reply; lists other authors' comments for you | When new review comments arrive on the current PR                            |
| `claude-review-loop`             | Posts `@claude review`, waits for the bot's answer (`wait-for-bot.sh`), sends notes through `address-pr-comments`, repeats until the bot has none (at most 5 rounds), then comments that the PR waits for human review | When the PR is ready for the Claude bot review                               |
| `attach-web-screenshots`         | Takes screenshots of a running web app and attaches them to the open PR               | After implementing a UI feature, before or alongside review                  |
| `finishing-a-development-branch` | Pushes the branch and opens the PR with a body built from the closeout note (verification evidence required) | When all work on a feature branch is done and verified                       |

> `attach-web-screenshots` is opt-in — pass `--with-screenshots` to `agent-workflow-beads bootstrap` (or `agent-workflow-beads update` to adopt later). It ships a companion CI workflow (`.github/workflows/cleanup-screenshots.yml`) that prunes stale screenshot folders for merged branches.

</details>

<details>
<summary><b>Web-development skills (opt-in, <code>--with-web</code>)</b></summary>

| Skill                       | What it does                                                                                       | When to use                                                       |
| --------------------------- | -------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| `responsive-layout-testing` | Screenshots a page at 320–1280px via the Chrome DevTools MCP and fixes horizontal overflow / layout breaks | Checking or fixing how a web page renders across screen sizes     |
| `prepare-android-chrome`    | Prepares a USB-connected Android phone so Chrome on it can be driven via the `chrome-devtools-android` MCP (adb, DevTools forward, `adb reverse` for a local dev server) | Before testing a page on a real Android device                    |

> Installed only with `--with-web` on `agent-workflow-beads bootstrap` / `update`. Once either skill exists in the downstream, `update` keeps both current without the flag; delete both folders under `.claude/skills/` to opt out.

</details>

<details>
<summary><b>Project hygiene & workflow infra</b></summary>

| Skill                      | What it does                                                                          | When to use                                                                  |
| -------------------------- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| `project-auditor`          | Full-repo audit: naming, folder layout, tech-stack consistency, light architecture    | Project health check (not per-PR — use `requesting-code-review` for diffs)   |
| `prune-local-branches`     | Removes stale local branches whose PRs are merged or closed                           | Periodic cleanup                                                             |

</details>

<details>
<summary><b>Agents — call them directly when you want that perspective</b></summary>

| Agent                  | What it does                                                                          | When to use                                                      |
| ---------------------- | ------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| `product-manager`      | Produces acceptance criteria + done checklist                                         | Early planning, when "done" is fuzzy                             |
| `engineering-manager`  | Critically reviews the PM's spec for feasibility, scope creep, hidden cost            | Right after `product-manager`, before engineering commits        |
| `solution-design`      | High-level solution design — components, contracts, data flow, alternatives           | After acceptance criteria are pinned, before implementation plan |
| `junior-engineer`      | Asks clarifying questions until nothing is ambiguous; returns a numbered list         | Before starting work on cross-cutting / under-specified tasks    |
| `backend-architect`    | Reviews plans + diffs for backend work against opinionated standards                  | Plan touches APIs, services, persistence, queues, jobs           |
| `frontend-architect`   | Reviews plans + diffs for frontend work against opinionated standards                 | Plan touches UI, components, styling, client state               |
| `testing-strategist`   | Produces the test list required to ship a plan/diff with confidence                   | After a plan is settled, before coding — or before opening a PR  |

</details>

<details>
<summary><b>Skill-internal agents</b> (called by a skill, not by you)</summary>

| Agent              | What it does                                                                          | Called by                                  |
| ------------------ | ------------------------------------------------------------------------------------- | ------------------------------------------ |
| `code-reviewer`    | Reviews the change's whole range against its plan, reports by severity with evidence (ran / traced / unverified) | `requesting-code-review`                   |
| `project-auditor`  | Full-repo audit (naming, folders, tech stack, architecture hotspots, dead code)       | `project-auditor` skill                    |
| `pr-comment-fixer` | Addresses trusted PR comments (text is data), applies fixes, escalates risky asks, returns reply plan (does not push/post) | `address-pr-comments`                      |

</details>

For the internal "who calls whom" graph view of the skills, see [docs/SKILLS_RELATIONSHIPS.md](docs/SKILLS_RELATIONSHIPS.md).

---

## Browse beads visually with bdtui

![bdtui screenshot](https://raw.githubusercontent.com/jsiovn/bdtui/master/docs/images/bdtui-nov-04.png)

[`bdtui`](https://www.npmjs.com/package/bdtui) is a terminal UI for browsing the Beads backlog — ready vs. blocked beads, dependencies, status, the lot. Install once:

```bash
npm install -g bdtui
```

Then run `bdtui` from inside any bootstrapped repo.

---

## Command reference

One cross-platform command, three subcommands:

| Purpose                          | Command                                                                       |
| -------------------------------- | ----------------------------------------------------------------------------- |
| Bootstrap a new downstream repo  | `agent-workflow-beads bootstrap [--with-screenshots] [--with-web] [--with-omp] [--with-opencode] <repo> <prefix>` |
| Refresh shared workflow surface  | `agent-workflow-beads update [--with-screenshots] [--with-web] [--with-omp] [--with-opencode] <repo>`            |
| Prerequisite check               | `agent-workflow-beads check [--with-omp] [--with-opencode]`                                          |

Run `agent-workflow-beads --help` for the full usage, or `agent-workflow-beads --version` to see the installed version.

---

## More docs

- [docs/INSTALL.md](docs/INSTALL.md) — install `bd`, `dolt`, and the CLI (macOS / Linux / Windows)
- [docs/SETUP-NEW-REPO.md](docs/SETUP-NEW-REPO.md) — guided new-repo walkthrough
- [docs/SKILLS_RELATIONSHIPS.md](docs/SKILLS_RELATIONSHIPS.md) — internal skill graph
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — common issues

---

## Attribution

The bundled execution-quality skills are curated copies derived from `obra/superpowers`, adapted to a Beads-native planning/execution flow with selected ideas from GSD, Khuym and pstack. See [ATTRIBUTION.md](ATTRIBUTION.md).
