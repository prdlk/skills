# `prdlk/skills`

A collection of skills for cross-platform agentic development, grouped into per-scope plugins. Install only the groups you need.

## Install

Add the marketplace once, then install groups by name (`<group>@prdlk`, see [Groups](#groups)).

**Claude Code**

```sh
claude plugin marketplace add prdlk/skills
claude plugin install core@prdlk
claude plugin install cloudflare@prdlk
```

**omp**

```sh
omp plugin marketplace add prdlk/skills
omp plugin install core@prdlk
omp plugin install neon@prdlk --scope project   # project-specific groups can install per project
```

**Codex**

```sh
codex plugin marketplace add prdlk/skills
codex plugin add core@prdlk
codex plugin add neon@prdlk
```

**opencode** (or any other agent, via [`skills`](https://github.com/vercel-labs/skills))

```sh
npx skills add prdlk/skills -g -a opencode                 # every group
npx skills add prdlk/skills/plugins/core -g -a opencode    # one group
```

## Groups

| Group | Skills for |
|---|---|
| `core` | Docs lookup, skill discovery, starred-repo search, and the skill builder. Baseline for every session. |
| `engineering` | Engineering workflow: design grilling, TDD, prototyping, QA, refactor planning, codebase architecture, merge conflicts, PR diagrams. |
| `brain` | Obsidian brain vault workflows: plan, review, reflect, ruminate, meditate. |
| `orchestration` | Multi-agent work across worktrees with workmux and Orca: spawn, coordinate, rebase, merge, open PRs. |
| `browser` | Browser automation with Ardia and Obscura. |
| `leaf` | Show documents, plans, and diffs to a human for review in the leaf terminal reader. |
| `devtools` | Local developer tooling: mise, Doppler, gum, openlogs. |
| `desktop` | Linux desktop extension authoring: kitty, Omarchy shell plugins, Vicinae. |
| `docs` | Documentation sites with Blume, AGENTS.md hierarchies, and de-slopped prose. |
| `design` | UI and visual design direction, UX laws, design critique, tldraw canvases. |
| `frontend` | React-ecosystem libraries: TanStack, shadcn/ui, json-render, React Email, web performance. |
| `remotion` | Remotion video creation, rendering, captions, and Studio. |
| `rust` | Rust guidelines, async patterns, and testing. |
| `go` | Idiomatic, concurrent Go. |
| `typescript` | Strict, precise TypeScript. |
| `python` | Python projects with uv. |
| `cloudflare` | Cloudflare developer platform and Zero Trust: Workers, Durable Objects, Agents SDK, Sandbox, storage, CLIs. |
| `neon` | Neon / Lakebase Postgres backend: database, auth, functions, object storage, AI gateway, realtime. |
| `data` | DuckDB querying and docs, and Absurd durable workflows. |

## Layout

```
plugins/<group>/skills/<name>/SKILL.md        skills (source of truth)
plugins/<group>/.claude-plugin/plugin.json    plugin manifest for the group
plugins/<group>/commands/<cmd>.md             plugin slash commands, invoked as /<group>:<cmd>
.claude-plugin/marketplace.json               marketplace catalog for Claude Code, omp, Codex; one entry per group
```

To add a skill, create `plugins/<group>/skills/<name>/SKILL.md`. Its frontmatter `name` must match `<name>`, and `<name>` must be unique across all groups.

Or run `/core:build-new-skill <name> [doc-url ...]` in omp (or `/skill:skill-builder <name> [doc-url ...]` before the plugin is upgraded). The `skill-builder` skill interviews you with `ask` forms, asks which group the skill belongs to, has its `skill-researcher` subagent read the links with Exa and distill library docs with Context7, runs a gap analysis, writes the skill, adding slash commands, subagents, custom tools, or scripts only with your approval, and links it into `~/.omp/agent/skills`, `~/.agents/skills`, and `~/.claude/skills` (subagents and tools into `~/.omp/agent/agents` and `~/.omp/agent/tools`). Skills built this way stay out of `.github/skill-sources.json`.

## Upstream sync

Skills vendored from other repositories are listed in `.github/skill-sources.json` (`repo`, `path`, required `group`, optional `ref` branch, tag, or full commit SHA; pin to a tag or commit when upstream has removed the skill from its default branch). Each one is written to `plugins/<group>/skills/<name>`. The `Sync skills` workflow (`.github/workflows/sync-skills.yml`) runs every Monday, Wednesday, and Friday at 06:17 UTC and on demand: it replaces each listed skill with the upstream copy, records the upstream `commit`, and pushes any changes to the default branch. Direct edits to a listed skill are overwritten; skills absent from the manifest are left alone.

To keep a local change to a vendored skill, put it in `.github/skill-patches/<name>.patch`, a unified diff relative to the skill directory (`a/SKILL.md`, `b/SKILL.md`). The sync applies it to every fresh upstream copy. If upstream changes make it stop applying, that skill fails the sync and keeps its current contents until the patch is refreshed. `deepinit` uses this to never create `AGENTS.md` in documentation directories.

Run it locally with `.github/scripts/sync-skills.sh [skill...]`.
