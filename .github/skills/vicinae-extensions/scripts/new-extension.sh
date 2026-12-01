#!/usr/bin/env bash
# Scaffold a Vicinae extension in the Bun-workspaces monorepo, creating the
# monorepo root and the shared kit package on first use.
#
# Usage: new-extension.sh <name> --title <title> --description <text>
#            --command <cmd>:<view|no-view>[:<Title>] [--command ...]
#            [--dir <monorepo>] [--author <user>] [--api-version <range>] [--no-install]
#
# --dir defaults to $VICINAE_EXTENSIONS_DIR. --author defaults to $VICINAE_AUTHOR,
# else prdlk. --api-version defaults to ^<version reported by `vicinae version`>.
# Creates extensions/<name>/ with its manifest, tsconfig, icon, and one entry point
# per command, runs `bun install` at the root and `vici lint`, and prints the files.
set -euo pipefail

usage() { sed -n '2,13s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; }
die() { echo "new-extension: $*" >&2; exit 1; }

assets=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../assets" && pwd)
dir=${VICINAE_EXTENSIONS_DIR:-} author=${VICINAE_AUTHOR:-prdlk} api_version="" install=1
name="" title="" description="" commands=()

while (($#)); do
  case $1 in
  --title) title=$2; shift 2 ;;
  --description) description=$2; shift 2 ;;
  --command) commands+=("$2"); shift 2 ;;
  --dir) dir=$2; shift 2 ;;
  --author) author=$2; shift 2 ;;
  --api-version) api_version=$2; shift 2 ;;
  --no-install) install=0; shift ;;
  -h | --help) usage; exit 0 ;;
  -*) usage >&2; exit 2 ;;
  *) [[ -z $name ]] || { usage >&2; exit 2; }; name=$1; shift ;;
  esac
done

[[ -n $name && -n $title && -n $description && ${#commands[@]} -gt 0 ]] || { usage >&2; exit 2; }
[[ -n $dir ]] || die "set VICINAE_EXTENSIONS_DIR or pass --dir"
[[ $name =~ ^[a-z0-9~-][a-z0-9_~-]*$ && ${#name} -ge 3 ]] ||
  die "name '$name' must be lowercase [a-z0-9-_~] and at least 3 characters"
[[ $title =~ ^[^[:space:]]+( [^[:space:]]+)*$ && ${#title} -ge 2 ]] ||
  die "title must be at least 2 characters with no leading, trailing, or double spaces"
((${#description} >= 16)) || die "description must be at least 16 characters"
[[ $author =~ ^[a-zA-Z0-9*~-][a-zA-Z0-9*._~-]*$ ]] || die "author '$author' is not a valid username"

if [[ -z $api_version ]]; then
  v=$(vicinae version 2>/dev/null | sed -n 's/^Version v\([0-9][0-9.]*\).*/\1/p') ||
    true
  [[ -n $v ]] || die "could not read \`vicinae version\`; pass --api-version"
  api_version="^$v"
fi

# Title Case from a kebab-case command name.
title_case() { sed -E 's/[-_.~]+/ /g; s/(^| )([a-z])/\1\u\2/g' <<<"$1"; }

commands_json='[]'
declare -A seen=()
for spec in "${commands[@]}"; do
  IFS=: read -r cmd mode cmd_title <<<"$spec"
  [[ $cmd =~ ^[a-z0-9~-][a-zA-Z0-9._~-]*$ && ${#cmd} -ge 2 ]] ||
    die "command name '$cmd' must match [a-z0-9-~][a-zA-Z0-9-._~]* (2+ characters)"
  [[ $mode == view || $mode == no-view ]] || die "command '$cmd': mode must be view or no-view"
  [[ -z ${seen[$cmd]:-} ]] || die "duplicate command '$cmd'"
  seen[$cmd]=$mode
  cmd_title=${cmd_title:-$(title_case "$cmd")}
  commands_json=$(jq --arg n "$cmd" --arg t "$cmd_title" --arg m "$mode" \
    '. + [{name: $n, title: $t, description: $t, mode: $m}]' <<<"$commands_json")
done

created=()
copy_new() { # copy $1 to $2 unless $2 exists
  [[ -e $2 ]] && return 0
  mkdir -p "$(dirname "$2")"
  cp -R "$1" "$2"
  created+=("$2")
}

mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
kit_name=$(jq -r .name "$assets/kit/package.json")
if [[ ! -f $dir/package.json ]]; then
  for f in package.json bunfig.toml biome.json tsconfig.base.json; do copy_new "$assets/root/$f" "$dir/$f"; done
  copy_new "$assets/root/gitignore" "$dir/.gitignore"
elif ! jq -e '.workspaces | index("extensions/*")' "$dir/package.json" >/dev/null; then
  die "$dir/package.json exists but its workspaces don't include extensions/*"
fi
copy_new "$assets/kit" "$dir/packages/kit"

ext=$dir/extensions/$name
[[ ! -e $ext ]] || die "$ext already exists"
mkdir -p "$ext/src" "$ext/assets"

jq -n --arg name "$name" --arg title "$title" --arg desc "$description" --arg author "$author" \
  --arg api "$api_version" --arg kit "$kit_name" --argjson commands "$commands_json" '{
    "$schema": "https://raw.githubusercontent.com/vicinaehq/vicinae/refs/heads/main/extra/schemas/extension.json",
    name: $name, title: $title, description: $desc,
    categories: [], license: "MIT", author: $author, contributors: [], pastContributors: [],
    icon: "extension_icon.png", commands: $commands, preferences: [],
    scripts: {build: "vici build", dev: "vici develop", lint: "vici lint",
              format: "biome format --write src", typecheck: "tsc --noEmit"},
    dependencies: {"@vicinae/api": $api, ($kit): "workspace:*"}
  }' >"$ext/package.json"
created+=("$ext/package.json")

jq -n '{extends: "../../tsconfig.base.json", include: ["src/**/*", "vicinae-env.d.ts"]}' >"$ext/tsconfig.json"
created+=("$ext/tsconfig.json")
copy_new "$assets/extension/extension_icon.png" "$ext/assets/extension_icon.png"
for cmd in "${!seen[@]}"; do
  if [[ ${seen[$cmd]} == view ]]; then
    copy_new "$assets/extension/view.tsx" "$ext/src/$cmd.tsx"
  else
    copy_new "$assets/extension/no-view.ts" "$ext/src/$cmd.ts"
  fi
done
printf '# %s\n\n%s\n' "$title" "$description" >"$ext/README.md"
created+=("$ext/README.md")

if ((install)); then
  (cd "$dir" && bun install) >&2 || die "bun install failed in $dir"
  (cd "$dir" && ./node_modules/.bin/biome format --write "$ext") >&2 || die "biome format failed for $ext"
  (cd "$ext" && bun run lint) >&2 || die "vici lint failed for $ext"
fi

printf '%s\n' "${created[@]}"
