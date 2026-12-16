#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Author: Ryo Nakagami
# Revised: 2026-12-16
# Script: git-check-visibility.sh
# Description:
#   Reports the visibility (public / private / internal) of the remote
#   repositories configured for the current Git repository.
#
#   Steps:
#     1. Parse command-line options.
#     2. List the remotes (`git remote`) and their fetch URLs.
#     3. Parse each URL into host and repository path, and detect the
#        hosting provider from the host name.
#     4. Ask the provider for the visibility
#        (GitHub: `gh repo view --json visibility,isPrivate,url`).
#     5. Print a table, or JSON with --json.
#
# Options:
#    -r, --remote <name>  Check only this remote (default: all remotes)
#    -j, --json           Output in JSON format
#    -h, --help           Show this help message
#
# Usage:
#   git-check-visibility.sh
#   git-check-visibility.sh -r origin
#   git-check-visibility.sh --json | jq -r '.[] | select(.is_private == false) | .remote'
#
# Notes:
#   - Supported providers: GitHub (requires `gh`, authenticated).
#     GitLab is detected but not supported yet (reported as "unsupported").
#   - SSH host aliases from ~/.ssh/config (e.g. `github-work:owner/repo`)
#     are resolved to the real host name with `ssh -G`.
#   - Exit status is 1 if any remote could not be checked, 0 otherwise.
# -----------------------------------------------------------------------------

set -euo pipefail

# ---- Load dependencies ----
# shellcheck source=lib/docstring.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/docstring.sh"

# ---- Process command line arguments ----
REMOTE=""
JSON=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    -r|--remote)
      if [[ -z "${2:-}" ]]; then
        echo "Error: $1 requires a remote name." >&2
        exit 1
      fi
      REMOTE="$2"
      shift
      ;;
    -j|--json) JSON=true ;;
    -h|--help)
      usage_helper "$0"
      exit 0
      ;;
    *)
      echo "Error: Unknown option $1" >&2
      usage_helper "$0"
      exit 1
      ;;
  esac
  shift
done

# ---- Input Validation ----
if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "Error: not inside a Git repository." >&2
  exit 1
fi

if [[ -n "$REMOTE" ]]; then
  if ! git remote get-url "$REMOTE" >/dev/null 2>&1; then
    echo "Error: no such remote: $REMOTE" >&2
    exit 1
  fi
  remotes=("$REMOTE")
else
  mapfile -t remotes < <(git remote)
  if [[ ${#remotes[@]} -eq 0 ]]; then
    echo "Error: no remote is configured (see \`git remote -v\`)." >&2
    exit 1
  fi
fi

# ---- Helpers ----
json_str() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  printf '"%s"' "$s"
}

json_or_null() { [[ -n "$1" ]] && json_str "$1" || printf 'null'; }

# Resolves an SSH host alias to its real host name (identity if ssh is absent).
resolve_ssh_host() {
  local host=$1 real=""
  if command -v ssh >/dev/null 2>&1; then
    real=$(ssh -G "$host" 2>/dev/null | awk '$1 == "hostname" {print $2; exit}')
  fi
  printf '%s' "${real:-$host}"
}

# Parses a remote URL and prints "<host>\t<owner/repo path>".
# Supports https://, http://, ssh://, git:// and scp-like (user@host:path) URLs.
parse_url() {
  local url=$1 host path
  if [[ "$url" =~ ^(https?|git)://([^@/]+@)?([^/:]+)(:[0-9]+)?/(.+)$ ]]; then
    host=${BASH_REMATCH[3]}
    path=${BASH_REMATCH[5]}
  elif [[ "$url" =~ ^ssh://([^@/]+@)?([^/:]+)(:[0-9]+)?/(.+)$ ]]; then
    host=$(resolve_ssh_host "${BASH_REMATCH[2]}")
    path=${BASH_REMATCH[4]}
  elif [[ "$url" =~ ^([^@/]+@)?([^/:]+):(.+)$ ]]; then
    host=$(resolve_ssh_host "${BASH_REMATCH[2]}")
    path=${BASH_REMATCH[3]}
  else
    return 1
  fi
  path=${path%/}
  path=${path%.git}
  printf '%s\t%s\n' "$host" "$path"
}

# Detects the hosting provider from a host name.
detect_provider() {
  case "${1,,}" in
    *github*) echo github ;;
    *gitlab*) echo gitlab ;;
    *)        echo unknown ;;
  esac
}

# Each check_<provider> function takes <host> <path> and prints
# "<visibility>\t<is_private>\t<web url>", or prints an error to stderr and
# returns non-zero. Add check_gitlab here to support GitLab.
# They are called indirectly as "check_$provider".
# shellcheck disable=SC2317
check_github() {
  local host=$1 path=$2
  if ! command -v gh >/dev/null 2>&1; then
    echo "gh is not installed" >&2
    return 1
  fi
  gh repo view "$host/$path" --json visibility,isPrivate,url \
    --jq '[(.visibility | ascii_downcase), .isPrivate, .url] | @tsv'
}

# ---- Check each remote ----
names=() urls=() providers=() visibilities=() privates=() web_urls=() errors=()
status=0

for name in "${remotes[@]}"; do
  url=$(git remote get-url "$name")
  provider="" visibility="" private="" web_url="" error=""

  if ! parsed=$(parse_url "$url"); then
    provider=unknown
    error="cannot parse remote URL"
  else
    IFS=$'\t' read -r host path <<<"$parsed"
    provider=$(detect_provider "$host")
    if declare -F "check_$provider" >/dev/null; then
      if result=$("check_$provider" "$host" "$path" 2>&1); then
        IFS=$'\t' read -r visibility private web_url <<<"$result"
      else
        error=$(tail -n 1 <<<"$result")
      fi
    else
      error="unsupported provider"
    fi
  fi

  [[ -n "$error" ]] && status=1
  names+=("$name") urls+=("$url") providers+=("$provider")
  visibilities+=("$visibility") privates+=("$private")
  web_urls+=("$web_url") errors+=("$error")
done

# ---- Output ----
if [[ "$JSON" == true ]]; then
  printf '['
  for i in "${!names[@]}"; do
    [[ $i -gt 0 ]] && printf ','
    printf '\n  {"remote": %s, "url": %s, "provider": %s, "visibility": %s, "is_private": %s, "web_url": %s, "error": %s}' \
      "$(json_str "${names[$i]}")" "$(json_str "${urls[$i]}")" \
      "$(json_str "${providers[$i]}")" "$(json_or_null "${visibilities[$i]}")" \
      "${privates[$i]:-null}" "$(json_or_null "${web_urls[$i]}")" \
      "$(json_or_null "${errors[$i]}")"
  done
  printf '\n]\n'
  exit "$status"
fi

width=6
for name in "${names[@]}"; do
  (( ${#name} > width )) && width=${#name}
done

printf '%-*s  %-8s  %-10s  %s\n' "$width" "REMOTE" "PROVIDER" "VISIBILITY" "URL"
for i in "${!names[@]}"; do
  if [[ -n "${errors[$i]}" ]]; then
    printf '%-*s  %-8s  %-10s  %s (%s)\n' "$width" "${names[$i]}" \
      "${providers[$i]}" "-" "${urls[$i]}" "${errors[$i]}"
  else
    printf '%-*s  %-8s  %-10s  %s\n' "$width" "${names[$i]}" \
      "${providers[$i]}" "${visibilities[$i]}" "${web_urls[$i]}"
  fi
done

exit "$status"
