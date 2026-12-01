# Patterns

Proven shapes for extensions that wrap existing functionality. The shared kit (`@prdlk/vicinae-kit`, in `packages/kit/src/` of the monorepo) holds the reusable parts:

| Export | Purpose |
|---|---|
| `run(cmd, args, { input, timeoutMs, cwd, extraPath, env })` | `execFile` with an argv array, launcher-safe PATH, closed stdin, 30 s timeout, 16 MiB buffer. Rejects with `CommandError` (`code`, `stderr`) with a toast-ready message |
| `searchPath(extra)` | The PATH `run` uses: `extra`, the inherited PATH, `~/.local/bin`, mise shims, `~/.bun/bin`, `~/.cargo/bin`, `~/go/bin`, and the system dirs |
| `useAsync(fn, deps, { initialData, execute })` | `{ data, error, isLoading, revalidate }`; drops superseded results and keeps the last data on error |
| `fetchJson<T>(url, { headers, timeoutMs, … })` | `fetch` with a timeout (15 s); throws `HttpError` on non-2xx, mapping 401/403 to "credentials rejected" |
| `showFailure(title, error)` | A failure toast carrying the error's message |

Add new shared helpers to the kit rather than copying them between extensions. Every extension depends on the kit through `"@prdlk/vicinae-kit": "workspace:*"`; esbuild bundles it into each command.

## Every view: four states

Render loading, error, empty, and success separately. Errors are actionable: say what failed and offer Retry, plus Open Preferences when configuration could be the cause.

```tsx
const { data, error, isLoading, revalidate } = useAsync(() => listIssues(prefs), [prefs.baseUrl]);

return (
  <List isLoading={isLoading}>
    {error ? (
      <List.EmptyView
        title="Could not load issues"
        description={error.message}
        icon={Icon.Warning}
        actions={
          <ActionPanel>
            <Action title="Retry" icon={Icon.RotateAntiClockwise} onAction={revalidate} />
            <Action title="Open Preferences" icon={Icon.Gear} onAction={openExtensionPreferences} />
          </ActionPanel>
        }
      />
    ) : data?.length === 0 ? (
      <List.EmptyView title="No open issues" icon={Icon.Check} />
    ) : (
      data?.map((issue) => <List.Item key={issue.id} title={issue.title} actions={…} />)
    )}
  </List>
);
```

Never throw at module scope (for example, when reading a missing preference); a module-scope throw crashes the command before it can render an error view.

## Wrapping a CLI

```ts
import { getPreferenceValues } from "@vicinae/api";
import { run } from "@prdlk/vicinae-kit";

const { "extra-path": extraPath = "" } = getPreferenceValues<Preferences>();

export async function listSessions(): Promise<Session[]> {
  const out = await run("tmux", ["list-sessions", "-F", "#{session_name}\t#{session_windows}"], {
    extraPath: extraPath.split(":").filter(Boolean),
    timeoutMs: 5_000,
  });
  return out.trim().split("\n").filter(Boolean).map(parseSession);
}
```

- Arguments are an array; user input is never spliced into a command string. Prefer the CLI's machine-readable output (`--json`, `-F`, `--porcelain`).
- Pass the CLI's non-interactive flags (`--yes`, `--no-input`, `--nostdin`) so it never waits for a prompt.
- If the tool may be missing, give the extension an optional `textfield` preference such as `extra-path` and pass it as `extraPath`. When `run` fails with `code === "ENOENT"`, render a `Detail` with install instructions, an `Action.CopyToClipboard` holding the install command, and a Retry action.
- Never download binaries; the user installs the tools themselves.

## Calling an HTTP API

Put the token in a `password` preference (`required: true`) and the base URL in a `textfield`.

```ts
const { "api-token": token, "base-url": baseUrl } = getPreferenceValues<Preferences>();

export function listIssues(): Promise<Issue[]> {
  return fetchJson<Issue[]>(new URL("/api/issues?state=open", baseUrl).toString(), {
    headers: { Authorization: `Bearer ${token}` },
  });
}
```

Never log tokens or put them in `Cache`. Data derived from secrets goes in `LocalStorage`.

## Remote search with paging

```tsx
const [query, setQuery] = useState("");
const [page, setPage] = useState(1);
const { data, isLoading } = useAsync(() => search(query, page), [query, page]);

<List
  isLoading={isLoading}
  filtering={false}
  throttle
  onSearchTextChange={(q) => { setQuery(q); setPage(1); }}
  pagination={{ hasMore: data?.hasMore ?? false, onLoadMore: () => setPage((p) => p + 1) }}
>
```

When pages should append rather than replace, accumulate them into a separate state array.

## Background refresh plus an instant view

A no-view command with `"interval": "5m"` refreshes a `Cache`, and the view seeds its state from that cache before revalidating.

```ts
// src/refresh.ts  (manifest: "mode": "no-view", "interval": "5m")
const cache = new Cache({ namespace: "usage" });

export default async function Refresh(props: LaunchProps) {
  try {
    cache.set("snapshot-v1", JSON.stringify(await fetchUsage()));
    if (props.launchType !== LaunchType.Background) await showHUD("Usage refreshed");
  } catch (error) {
    if (props.launchType !== LaunchType.Background) await showFailure("Refresh failed", error);
  }
}
```

```tsx
// src/usage.tsx
const cache = new Cache({ namespace: "usage" });
const cached = cache.get("snapshot-v1");
const { data } = useAsync(fetchUsage, [], { initialData: cached ? JSON.parse(cached) : undefined });
```

Version cache keys (`-v1`) so a shape change doesn't load stale JSON.

## Terminal hand-off

```ts
await runInTerminal(["ssh", host]);                       // argv, no shell
await closeMainWindow();

// A shell is needed: pass values as positional parameters, never interpolate them.
await runInTerminal(["bash", "-c", 'cd -- "$1" && exec "$SHELL"', "bash", directory], { hold: false });
```

## Deleting files

`trash()` and `Action.Trash` call `rm -r` directly. Use them only behind a confirmation:

```ts
if (await confirmAlert({
  title: `Delete ${paths.length} file(s) permanently?`,
  message: "Vicinae removes them immediately; they don't go to the trash.",
  primaryAction: { title: "Delete Permanently", style: Alert.ActionStyle.Destructive },
})) {
  await trash(paths);
}
```

## Streaming AI

```tsx
const [text, setText] = useState("");
useEffect(() => {
  if (!environment.canAccess(AI)) return void setText("Configure an AI provider in Vicinae settings.");
  const controller = new AbortController();
  const answer = AI.ask(prompt, { signal: controller.signal });
  answer.on("data", (chunk) => setText((t) => t + chunk));
  answer.catch((error) => showFailure("AI request failed", error));
  return () => controller.abort();
}, [prompt]);
return <Detail markdown={text} isLoading={!text} />;
```

## Commands calling commands

`launchCommand({ name: "issue-detail", type: LaunchType.UserInitiated, context: { id } })`. The target reads `props.launchContext?.id`. Use it to reuse a view across commands instead of duplicating it.
