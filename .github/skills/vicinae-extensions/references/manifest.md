# Manifest (package.json) reference

The manifest is the extension's `package.json`. It has to pass two validators that disagree in places: the JSON schema behind `$schema`, and the Zod schema behind `vici lint`, `vici build`, and `vici develop`. Where they differ, the stricter rule is listed here. Vicinae shares the Raycast manifest format, minus the Raycast-only keys listed at the end.

## Top level

| Key | Rule |
|---|---|
| `$schema` | `https://raw.githubusercontent.com/vicinaehq/vicinae/refs/heads/main/extra/schemas/extension.json` |
| `name` | Required. `^[a-z0-9-~][a-z0-9-_~]*$`, 3-255 characters. Also the bundle directory name and the dev-session ID |
| `title` | Required. 2-255 characters, no leading, trailing, or double spaces |
| `description` | Required. 16-2048 characters |
| `icon` | Required. A PNG file name in `assets/` (512x512). `icon@dark.png` beside it is used in dark mode |
| `author` | Required. One username, `^[a-zA-Z0-9-*~][a-zA-Z0-9-*._~]*$`. Becomes part of every entrypoint ID: `@<author>/<name>:<command>` |
| `license` | Required. Exactly `"MIT"` |
| `commands` | Required. 1-100 command objects |
| `dependencies` | Required. Must contain `@vicinae/api` |
| `preferences` | Extension-wide preferences, shared by every command |
| `keywords` | Up to 12 unique strings, each 1-25 characters, no commas, tabs, or newlines |
| `platforms` | Any of `Linux`, `macOS`, `Windows`. Omitting it means all platforms |
| `categories`, `contributors`, `pastContributors`, `owner` | Optional metadata |
| `external` | Packages to leave unbundled and resolve at runtime |

## Command

```json
{
  "name": "search-issues",
  "title": "Search Issues",
  "subtitle": "Tracker",
  "description": "Search open issues by title",
  "mode": "view",
  "keywords": ["bugs"],
  "arguments": [],
  "preferences": []
}
```

| Key | Rule |
|---|---|
| `name` | Required. `^[a-z0-9-~][a-zA-Z0-9-._~]*$`, 2+ characters. Maps to `src/<name>.tsx` (view, must be `.tsx`) or `src/<name>.ts` (no-view) |
| `title`, `subtitle` | 2-255 characters, no leading, trailing, or double spaces. `title` is required |
| `description` | Required, non-blank |
| `mode` | `view` or `no-view`. `menu-bar` passes lint, but Vicinae silently drops it |
| `interval` | No-view only. `^(\d+)(s|m|h|d)$`, at least `10s` (e.g. `"5m"`). Runs the command in the background with `launchType === LaunchType.Background` |
| `icon` | PNG in `assets/`. Command icons may also ship `@dark` and `@light` variants |
| `keywords` | Same rules as the top-level key. Extra search terms for the root search |
| `arguments` | At most 3, enforced by you: `vici lint` accepts more, the JSON schema rejects them |
| `preferences` | Command-only preferences. A command preference with the same `name` overrides the extension one |
| `disabledByDefault` | Boolean; default `false` |

## Arguments

Inline inputs shown next to the command name in the root search. Every key is listed below. Variants are strict, so `vici lint` rejects unknown keys.

```json
{ "name": "query", "type": "text", "placeholder": "Issue title", "required": true }
{ "name": "token", "type": "password", "placeholder": "One-time token" }
{ "name": "state", "type": "dropdown", "placeholder": "State", "required": false,
  "data": [{ "title": "Open", "value": "open" }, { "title": "Closed", "value": "closed" }] }
```

Read them with `LaunchProps<{ arguments: Arguments.SearchIssues }>`, using the type generated in `vicinae-env.d.ts`. Optional arguments arrive as an empty string or `undefined`, so handle both.

## Preferences

Values the user sets in Vicinae's settings. Required preferences without a default are requested before the first run.

```json
{ "name": "api-token", "title": "API Token", "description": "Personal access token for the tracker API", "type": "password", "required": true }
{ "name": "base-url", "title": "Base URL", "description": "Tracker server URL", "type": "textfield", "required": true, "placeholder": "https://tracker.example.com" }
{ "name": "show-closed", "title": "Filters", "label": "Show closed issues", "description": "Include closed issues in results", "type": "checkbox", "required": false, "default": false }
{ "name": "sort", "title": "Sort", "description": "Result ordering", "type": "dropdown", "required": false, "default": "updated",
  "data": [{ "title": "Recently updated", "value": "updated" }, { "title": "Newest", "value": "created" }] }
{ "name": "extra-path", "title": "Additional PATH", "description": "Colon-separated directories searched for CLIs", "type": "textfield", "required": false }
```

- Types: `textfield`, `password`, `checkbox` (needs `label`), `dropdown` (needs `data`; `default` must be one of its values), `appPicker` (optional `multiple: true` returns an array), `file`, `directory`.
- Every preference needs `name`, `title`, `description` (8+ characters), `type`, and `required`. Variants are strict: `multiple` on `file`/`directory` and `placeholder` on `checkbox` fail `vici lint`.
- `default` may be per-platform: `{ "Linux": "…", "macOS": "…" }`.
- Read with `getPreferenceValues<Preferences.SearchIssues>()` (command) or `getPreferenceValues<Preferences>()` (extension). Checkboxes become `boolean`, dropdowns a union of their values, and everything else `string`. Non-required preferences are optional.

## Generated types

`vici build` and `vici develop` write `vicinae-env.d.ts` at the extension root. It declares a global `Preferences`, plus the namespaces `Preferences.<PascalCommand>` and `Arguments.<PascalCommand>` (command `say-hi` gives `Arguments.SayHi`). It is regenerated on every build and gitignored; never edit it. `tsc --noEmit` only sees it because the extension's tsconfig includes it, and it must exist first, so run `bun run build` or `bun run dev` once.

## Raycast keys Vicinae doesn't support

`resourceProvider`; `ai.skills`, `ai.mcp`, `ai.modelProvider` (Vicinae's `ai` has only `instructions` and `evals`); the tool functionality `"AI mention search"`; `menu-bar` commands (dropped). `vici build` 0.30.0 doesn't bundle `tools`.
