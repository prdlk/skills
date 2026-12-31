---
name: vicinae-extensions
description: Builds and extends Vicinae launcher extensions (TypeScript/React on @vicinae/api) in the user's Bun-workspaces monorepo. Covers scaffolding, view and no-view commands, arguments, preferences, List/Grid/Detail/Form UIs, wrapping local CLIs, HTTP APIs, and Vicinae's AI, and the vici build/lint/dev loop with live verification. Use for "create a vicinae extension", "port/implement X as a vicinae extension", a package.json with the Vicinae $schema, or @vicinae/api code; not for Raycast extensions, store publishing, Vicinae script commands or dmenu, or launcher configuration.
---

# Vicinae extensions

Vicinae extensions are npm packages whose `package.json` doubles as the manifest. Each command is a React component (view) or an async function (no-view) under `src/`. Vicinae runs the bundles in its own Node process. This skill builds them in a Bun-workspaces monorepo with a shared helper package, and verifies them against the running Vicinae.

Written against Vicinae v0.30.0 and @vicinae/api 0.30. Run `vicinae version` first. If it reports a newer minor version, check the changed APIs in https://docs.vicinae.com/llms.txt (and the installed typings in `node_modules/@vicinae/api/dist`) before trusting the references below.

## Rules

- Import from `@vicinae/api`, `react`, Node built-ins, and the shared kit `@prdlk/vicinae-kit`. Never import `@raycast/api` or `@raycast/utils`: Vicinae isn't strictly compatible, and unsupported Raycast symbols throw at runtime.
- A view returns exactly one root component: `List`, `Grid`, `Detail`, or `Form`. Never HTML, DOM elements, or fragments.
- A view command lives at `src/<name>.tsx` and a no-view command at `src/<name>.ts`, where `<name>` is the manifest command `name`.
- No-view commands `await` all their work (they unload when the function returns) and never navigate. Periodic work uses `"interval"` (at least `10s`) and checks `props.launchType === LaunchType.Background`. Use only the modes `view` and `no-view`; Vicinae drops `menu-bar`.
- At most 3 arguments per command. `vici lint` doesn't enforce this, so you must.
- Secrets go in `password` preferences or `Form.PasswordField`. Persist anything sensitive in `LocalStorage`, never in `Cache` or files. Copy secrets with `Clipboard.copy(value, { concealed: true })`. Never log them.
- Run programs with `run()` from the kit (argv arrays). Never build a shell string from user input or command output. When a shell is unavoidable, pass values as positional parameters: `["bash", "-c", script, "bash", ...values]`.
- `trash()` and `Action.Trash` permanently delete with no confirmation. Call `trash()` only after `confirmAlert` with a destructive "Delete Permanently" action, and never use `Action.Trash`.
- Depend on `"@vicinae/api": "^<installed vicinae version>"` (the scaffold does this). Never edit `vicinae-env.d.ts`: it's generated and gitignored.
- Don't commit unless the user asks.

## Monorepo

The monorepo lives at `$VICINAE_EXTENSIONS_DIR`. If that variable is unset, ask the user for the path and suggest they export it.

```
$VICINAE_EXTENSIONS_DIR/
  package.json            workspaces: extensions/*, packages/*; root devDependencies (typescript, @types/node, biome)
  bunfig.toml             linker = "hoisted" (vici's typecheck needs hoisted @types/node and react types)
  biome.json              Biome defaults (tabs, width 80, double quotes); ignores vicinae-env.d.ts
  tsconfig.base.json      compilerOptions shared by every extension
  packages/kit/           @prdlk/vicinae-kit: run, searchPath, useAsync, fetchJson, showFailure
  extensions/<name>/      one extension: package.json, tsconfig.json, src/, assets/, README.md
```

Use `bun` for every install and script.

## Create an extension

```sh
skill://vicinae-extensions/scripts/new-extension.sh issue-tracker \
  --title "Issue Tracker" --description "Search and triage tracker issues" \
  --command search-issues:view --command sync-issues:no-view:"Sync Issues"
```

The script creates the monorepo root and `packages/kit` on first use, then writes `extensions/<name>/` with:

- the manifest (author `prdlk`, MIT, `^<vicinae version>`)
- a tsconfig that includes `vicinae-env.d.ts`
- an icon and one entry point per command

It then runs `bun install`, formats the new files, runs `vici lint`, and prints what it created. It refuses to overwrite anything. Options: `--dir` (instead of the env var), `--author`, `--api-version`, `--no-install`. Afterwards:

1. Give each command a real `description` in `package.json`; the scaffold copies the title.
2. Replace the entry-point templates with the real implementation.
3. Swap `assets/extension_icon.png` for a real 512x512 PNG if the user has one.

## Add or change a command

1. Add the command to `commands` in `package.json`, following the rules in [references/manifest.md](references/manifest.md): name pattern, `mode`, `interval`, `keywords`, up to 3 `arguments`, and command-level `preferences`.
2. Create `src/<name>.tsx` (view) or `src/<name>.ts` (no-view) with a default export.
3. Run `bun run build` or start `bun run dev` once, so that `vicinae-env.d.ts` has the new `Arguments.<PascalName>` and `Preferences.<PascalName>` types. Then type the command with `LaunchProps<{ arguments: Arguments.SearchIssues }>` and `getPreferenceValues<Preferences.SearchIssues>()`.

## Write the UI and logic

- For components, props, actions, storage, environment, system APIs, AI, and deeplinks, read [references/api.md](references/api.md).
- For wrapping CLIs and HTTP APIs, the four view states, remote search with paging, background refresh plus cache, terminal hand-off, safe deletion, and streaming AI, read [references/patterns.md](references/patterns.md).
- @vicinae/api has no `usePromise`/`useFetch`/`useExec`. Use the kit's `useAsync`, `run`, and `fetchJson`, and put new shared helpers in `packages/kit` rather than copying them between extensions.

## Verify

Run these from `extensions/<name>/`. All must pass before you report the work done.

```sh
bun run build      # generates vicinae-env.d.ts, typechecks (fails on type errors), bundles, and INSTALLS
bun run typecheck  # tsc --noEmit
bun run lint       # vici lint: manifest only; also check the 3-argument limit yourself
bun run format     # biome format --write src
```

`bun run build` installs into `~/.local/share/vicinae/extensions/<name>`, first deleting any existing copy, including a running dev session's bundle. To check a build without installing, use `bunx vici build -o "$(mktemp -d)"`.

Then check the command against the running Vicinae:

1. Start `bun run dev` as a long-running background process. In omp, use `bash` with a `name` and the ready log `ready|Failed to ping`. `Failed to ping vicinae` means Vicinae isn't running; vici still exits 0, so read the output, and start Vicinae with `vicinae server`.
2. Confirm the entrypoint is registered: `vicinae cmd ls | grep '@<author>/<name>:'`. IDs are `@<author>/<manifest name>:<command>`, e.g. `@prdlk/issue-tracker:search-issues`.
3. Note the log length with `vicinae logs -n 100000 | wc -l`. Then launch with `vicinae cmd launch @<author>/<name>:<command>` (add `--cwd` or `-q` if the command uses them) and wait about 3 seconds.
4. Read only the new log lines and look for `Started extension <name>:<command>`, plus any ` error - ` lines such as `worker error: …`, `Got crash "<stack>"`, or `Worker <name>:<command> exited with code 1`. `vicinae cmd launch` exits 0 even when the command crashes. The extension's own `console.log` output appears in the dev terminal, not in `vicinae logs`.
5. Saving a file hot-reloads (`ready - Extension built` in the dev terminal); relaunch to recheck. Stop the dev process when done. The bundle stays installed and runs as a normal extension.

The docs describe a "(Dev)" title suffix for dev sessions; v0.30.0 shows a hammer icon instead. Don't rely on either.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Cannot find namespace 'Arguments'` / `'Preferences'` in tsc | The tsconfig must include `vicinae-env.d.ts`; run `bun run build` once to generate it |
| `Cannot find type definition file for 'node'` | The root `bunfig.toml` needs `linker = "hoisted"`, then `bun install` again |
| `Unable to find view command <name> at src/<name>.tsx` | View commands need the `.tsx` extension |
| `Type check failed:` during build | Fix the type errors. `vici develop` only prints them, but `vici build` stops |
| `<cmd> not found on the PATH Vicinae uses: …` | The CLI isn't on the launcher's PATH. Add its directory through an `extra-path` preference (see patterns) |
| `'<symbol>' from @raycast/api is not supported by Vicinae` | Replace the Raycast import with the @vicinae/api or kit equivalent |
| `Failed to launch command: Unknown command entrypoint` | Wrong ID, or the dev session isn't running. Copy the ID from `vicinae cmd ls` |
| `<path> is not a valid extension manifest: …` | Fix `package.json` against [references/manifest.md](references/manifest.md). Preference and argument objects reject unknown keys |

## Sources

Distilled on 2026-11-26 from:

- Vicinae extension docs: https://docs.vicinae.com/extensions/create, view-command, no-view-command, file-structure, manifest, arguments, preferences
- Vicinae API reference: https://docs.vicinae.com/extensions/api and its subpages (list, grid, detail, form, action-panel, actions, use-navigation, toast, alert, clipboard, cache, local-storage, environment, preferences, keyboard, images, colors, icons, oauth, ai, utilities, window-management, file-search, commands); https://docs.vicinae.com/deeplinks; https://docs.vicinae.com/extensions/raycast
- vicinaehq/vicinae at v0.30.0: `extra/schemas/extension.json`, `src/typescript/api` (vici build/develop/lint, manifest Zod schema), `extra/extension-boilerplate`, the server's manifest parser and IPC handler, and `raycast-api-compat`
- npm `@vicinae/api` 0.30.0 and 0.30.1 (typings, README, versions)
- Raycast manifest reference: https://developers.raycast.com/information/manifest
- vicinaehq/extensions store sources (pass, ai-token-usage, opencode, seerr, ssh, github; a survey of 113 manifests) and its extension-reviewer rules
- Live checks on Vicinae v0.30.0 with bun 1.4.5: the dev entrypoint ID, `vicinae cmd launch` exit codes, crash log lines, the vici build/lint behaviour in a Bun workspace
- Context7: no Vicinae library is indexed
