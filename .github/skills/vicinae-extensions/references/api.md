# @vicinae/api reference (0.30)

Everything imports from `@vicinae/api`. Each docs page has a Markdown twin at `<url>.md`, and https://docs.vicinae.com/llms.txt lists them all. When the typings and the docs disagree, the typings in `node_modules/@vicinae/api/dist` win.

## Root views

A view command's default export returns exactly one of these. Anything else (HTML, a fragment, a bare string) throws.

### List

```tsx
<List
  isLoading={isLoading}
  searchBarPlaceholder="Search issues"
  isShowingDetail={showDetail}
  filtering={false}                  // default true; turned off automatically by onSearchTextChange
  onSearchTextChange={setQuery}
  throttle                           // debounce onSearchTextChange for remote search
  pagination={{ onLoadMore, hasMore }}
  searchBarAccessory={
    <List.Dropdown tooltip="State" value={state} onChange={setState}>
      <List.Dropdown.Item title="Open" value="open" />
      <List.Dropdown.Item title="Closed" value="closed" />
    </List.Dropdown>
  }
>
  <List.Section title="Assigned" subtitle={`${items.length}`}>
    <List.Item
      id={item.id}
      title={item.title}
      subtitle={item.repo}
      keywords={[item.number]}
      icon={Icon.Circle}
      accessories={[{ text: item.author }, { tag: { value: "bug", color: Color.Red } }]}
      detail={<List.Item.Detail markdown={item.body} metadata={…} />}
      actions={<ActionPanel>…</ActionPanel>}
    />
  </List.Section>
  <List.EmptyView title="No issues" description="Try another query" icon={Icon.MagnifyingGlass} />
</List>
```

- Other `List` props: `navigationTitle`, `searchText`, `onSelectionChange(id)`, and `actions` (shown when nothing matches).
- Detail metadata: `List.Item.Detail.Metadata` containing `.Label` (title, text), `.TagList` with `.TagList.Item` (text, color), `.Separator`, and `.Link` (title, target, text).
- `List.Dropdown` also takes `defaultValue`, `storeValue`, `placeholder`, `isLoading`, and `throttle`; group options with `List.Dropdown.Section`.

### Grid

`<Grid columns={5} aspectRatio="3/2" fit={Grid.Fit.Fill} inset={Grid.Inset.Small}>` contains `Grid.Section` and `<Grid.Item content={…} title subtitle keywords actions />`. `content` is an image (emoji, URL, asset name, `Icon`) or `{ color: Color.Red }`. Grid has the same search, loading, selection, pagination, `EmptyView`, and `Dropdown` props as List.

### Detail

`<Detail markdown={md} isLoading navigationTitle metadata={<Detail.Metadata>…</Detail.Metadata>} actions={…} />`. The markdown renderer is basic: headings, lists, code, links, and images.

### Form

```tsx
<Form
  actions={
    <ActionPanel>
      <Action.SubmitForm title="Create" onSubmit={(values: Form.Values) => create(values)} />
    </ActionPanel>
  }
>
  <Form.TextField id="title" title="Title" error={titleError} onChange={validate} />
  <Form.TextArea id="body" title="Body" />
  <Form.PasswordField id="token" title="Token" />
  <Form.Checkbox id="draft" label="Draft" />
  <Form.Dropdown id="repo" title="Repo">
    <Form.Dropdown.Item title="api" value="api" />
  </Form.Dropdown>
  <Form.TagPicker id="labels" title="Labels">
    <Form.TagPicker.Item title="bug" value="bug" />
  </Form.TagPicker>
  <Form.DatePicker id="due" title="Due" type={Form.DatePicker.Type.Date} />
  <Form.FilePicker id="files" title="Files" allowMultipleSelection />
  <Form.Separator />
  <Form.Description title="Note" text="Created in the default project" />
</Form>
```

Every field takes `id` (required; its key in `values`), `title`, `info`, `error`, `defaultValue`/`value`, `onChange`, `onBlur`, `storeValue`, and `autoFocus`. Show validation errors through `error`. `FilePicker` also has `canChooseDirectories`, `canChooseFiles`, and `showHiddenFiles`.

## Actions

`actions={<ActionPanel>…</ActionPanel>}` on any item or view. The first action is the Enter default. Group actions with `ActionPanel.Section title` and nest rarer ones in `ActionPanel.Submenu title icon`.

| Action | Key props |
|---|---|
| `Action` | `title`, `icon`, `onAction`, `shortcut`, `style="destructive"` |
| `Action.CopyToClipboard` | `content`, `concealed`, `onCopy` (shows its own toast) |
| `Action.Paste` | `content` |
| `Action.Push` | `title`, `target={<View />}`. Prefer it to calling `push()` |
| `Action.OpenInBrowser` | `url` |
| `Action.Open` / `Action.OpenWith` | `target`, `app` / `path` |
| `Action.ShowInFinder` | `path`, `select` |
| `Action.RunInTerminal` | `args: string[]`, `options` (see runInTerminal) |
| `Action.SubmitForm` | `onSubmit(values)` |
| `Action.Trash` | `paths`. **Permanently deletes with no confirmation**; don't use it (see SKILL.md rules) |

Shortcuts: prefer `Keyboard.Shortcut.Common.{Copy, Open, Refresh, Remove, Edit, New, Pin, …}`, which follow the user's keybindings. Otherwise use `{ key: "r", modifiers: ["ctrl", "shift"] }` (modifiers: `cmd`, `ctrl`, `opt`, `shift`).

## Navigation

`const { push, pop } = useNavigation();`. Keep stacks shallow (no more than about 5 levels). `popToRoot({ clearSearchBar })` resets to the command's root view. No-view commands can't navigate.

## Feedback

- **Toast**: `const t = await showToast({ style: Toast.Style.Animated, title: "Syncing…" })`, then set `t.style`, `t.title`, `t.message` to update it, or call `t.hide()`. Styles are `Success`, `Failure`, and `Animated`. Show one toast at a time: hide the animated toast before showing a separate result toast.
- **HUD**: `await showHUD("Copied")` closes the window and flashes a message. Use it to finish no-view commands, and skip it for background launches.
- **Alert**: `if (await confirmAlert({ title, message, primaryAction: { title: "Delete", style: Alert.ActionStyle.Destructive } })) …` resolves to a boolean.
- **Desktop notification**: `sendDesktopNotification({ title, body, icon, urgency })`.
- **Command subtitle**: `await updateCommandMetadata({ subtitle: "12 open" })`; pass `null` to clear it.

## Data

| API | Use for | Notes |
|---|---|---|
| `new Cache({ namespace?, ttl?, capacity? })` | Fast, disposable data: API responses, last results | Synchronous, strings only (JSON-encode), LRU-evicted (10 MB default), TTL in ms, not encrypted, shared across the extension's commands unless namespaced. Methods: `get`, `set(key, value, { ttl })`, `has`, `remove`, `clear`, `subscribe` |
| `LocalStorage` | Durable state and sensitive values | Async: `getItem<T>`, `setItem`, `removeItem`, `allItems`, `clear`. Values are string, number, or boolean. Never evicted. There is no `LocalStorage.set` |
| `environment.supportPath` | Files the extension owns | Writable directory |
| `Clipboard` | `copy(content, { concealed })`, `paste`, `read`, `readText`, `clear` | `concealed: true` for secrets |

## Environment and launch

- `environment`: `extensionName`, `commandName`, `commandMode`, `isDevelopment`, `assetsPath`, `supportPath`, `appearance`, `launchType`, `vicinaeVersion { tag, commit }`, and `canAccess(api)` (for `AI`, `WindowManagement`, `FileSearch`, `BrowserExtension`, `Wallpaper`).
- `LaunchProps`: `arguments`, `launchType` (`LaunchType.UserInitiated`, `Background`, `CommandLine`), `launchContext`, `fallbackText`, and `cwd` (set when launched via `vicinae cmd launch --cwd`).
- `launchCommand({ name, type: LaunchType.UserInitiated, arguments, context, fallbackText, extensionName?, ownerOrAuthorName? })` starts another command; the target reads `props.launchContext`.

## System

- `open(target, app?)`, `showInFileBrowser(path, { select })`, `getApplications()`, `getDefaultApplication(path)`, `getFrontmostApplication()`.
- `runInTerminal(args: string[], { hold, workingDirectory, title, appId })`: argv, no shell; uses xdg-terminal-exec, and the options are hints.
- `closeMainWindow({ clearRootSearch, popToRootType })`, `popToRoot`, `clearSearchBar`.
- `getSelectedText()` reads the primary selection.
- `WindowManagement.getWindows() / getActiveWindow() / getWorkspaces() / getActiveWorkspace() / getWindowsOnActiveWorkspace() / getScreens()`; each window has `focus()`. Check `environment.canAccess(WindowManagement)` first.
- `FileSearch.search(query)` searches Vicinae's file index and returns `{ path, mimeType }`. Check `canAccess(FileSearch)` first.
- `openExtensionPreferences()`, `openCommandPreferences()`.

## AI

```ts
if (!environment.canAccess(AI)) throw new Error("No AI provider configured in Vicinae");
const models = await AI.getModels();          // { id, name }[]
const answer = AI.ask(prompt, { model, signal });
answer.on("data", (chunk) => setText((t) => t + chunk));
const full = await answer;
```

Without `model`, `AI.ask` uses the default from Vicinae's AI settings and throws if none is set. The docs page says only "Coming soon"; this API comes from the 0.30 typings.

## Images, icons, colors

- An image is an `Icon.*` value, an emoji, an asset file name, a URL, `{ fileIcon: path }`, `{ source, tintColor, mask: Image.Mask.Circle, fallback }`, or `{ light, dark }`.
- `Color.{Red, Orange, Yellow, Green, Blue, Purple, Magenta, PrimaryText, SecondaryText}`, any CSS color, or `{ light, dark }`.

## Deeplinks

`vicinae://launch/@<author>/<name>/<command>` (add `?arguments=<url-encoded JSON>` or `fallbackText=`). Run it with `vicinae deeplink '<link>'`. For scripted launches, `vicinae cmd launch @<author>/<name>:<command>` is simpler.
