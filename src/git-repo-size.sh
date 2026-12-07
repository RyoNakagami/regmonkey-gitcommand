#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Author: Ryo Nakagami
# Revised: 2026-11-20
# Script: git-repo-size.sh
# Description:
#   Reports the size of the current Git repository from several angles:
#   working directory, GitHub disk usage, local .git, packed history of all
#   refs, and tracked files at HEAD. Optionally breaks the numbers down per
#   branch (local and remote-tracking).
#
#   Steps:
#     1. Parse command-line options.
#     2. Collect repository-wide sizes (du, gh, git pack-objects, git ls-tree).
#     3. With --detail, collect history and tracked-file sizes per branch.
#     4. Print a human-readable table, or JSON with --json.
#
# Options:
#    -d, --detail   Also show per-branch details (history size, tracked files)
#    -j, --json     Output in JSON format (sizes in bytes)
#    -h, --help     Show this help message
#
# Usage:
#   git-repo-size.sh
#   git-repo-size.sh --detail
#   git-repo-size.sh --detail --json | jq '.branches[] | {name, history_bytes}'
#
# Notes:
#   - Can be run from anywhere inside the repository.
#   - "History" sizes are the packed (compressed) size of every object
#     reachable from the given ref(s), as computed by `git pack-objects`.
#   - GitHub disk usage requires `gh` to be installed and authenticated;
#     it is reported as unavailable (null in JSON) otherwise.
#   - Requires GNU coreutils (`du -b`, `numfmt`).
# -----------------------------------------------------------------------------

set -euo pipefail

# ---- Load dependencies ----
# shellcheck source=lib/docstring.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/docstring.sh"

# ---- Process command line arguments ----
DETAIL=false
JSON=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--detail) DETAIL=true ;;
    -j|--json)   JSON=true ;;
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
if ! toplevel=$(git rev-parse --show-toplevel 2>/dev/null); then
  echo "Error: not inside a Git repository." >&2
  exit 1
fi
cd "$toplevel"
git_dir=$(git rev-parse --git-common-dir)

# ---- Helpers ----
human() { numfmt --to=iec --suffix=B "$1"; }

json_str() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  printf '"%s"' "$s"
}

# Packed size (bytes) of all objects reachable from the revisions on stdin.
history_bytes() { git pack-objects "$@" --stdout -q | wc -c; }

# Prints "<file count> <total bytes>" of blobs tracked at the given tree-ish.
tracked_stats() {
  if git rev-parse -q --verify "$1^{tree}" >/dev/null; then
    git ls-tree -r -l "$1" | awk '$4!="-"{n++; s+=$4} END{print n+0, s+0}'
  else
    echo "0 0"
  fi
}

# ---- Collect repository-wide sizes ----
local_dir_bytes=$(du -sb . | cut -f1)
git_dir_bytes=$(du -sb "$git_dir" | cut -f1)
all_history_bytes=$(history_bytes --all </dev/null)
read -r head_files head_bytes < <(tracked_stats HEAD)

github_kb=$(gh repo view --json diskUsage --jq .diskUsage 2>/dev/null || true)
[[ "$github_kb" =~ ^[0-9]+$ ]] || github_kb=""

# ---- Collect per-branch sizes ----
branch_names=() branch_refs=() branch_current=()
branch_history=() branch_files=() branch_tracked=()

if [[ "$DETAIL" == true ]]; then
  current_ref=$(git symbolic-ref -q HEAD || true)
  while IFS=$'\t' read -r ref name symref; do
    [[ -n "$symref" ]] && continue   # skip symbolic refs such as origin/HEAD
    branch_names+=("$name")
    branch_refs+=("$ref")
    branch_current+=("$([[ "$ref" == "$current_ref" ]] && echo true || echo false)")
    branch_history+=("$(echo "$ref" | history_bytes --revs)")
    read -r files bytes < <(tracked_stats "$ref")
    branch_files+=("$files")
    branch_tracked+=("$bytes")
  done < <(
    git for-each-ref \
      --format='%(refname)%09%(refname:short)%09%(symref)' \
      refs/heads refs/remotes
  )
fi

# ---- Output ----
if [[ "$JSON" == true ]]; then
  printf '{\n'
  printf '  "local_dir_bytes": %s,\n' "$local_dir_bytes"
  printf '  "github_bytes": %s,\n' "$([[ -n "$github_kb" ]] && echo $((github_kb * 1024)) || echo null)"
  printf '  "git_dir_bytes": %s,\n' "$git_dir_bytes"
  printf '  "all_history_bytes": %s,\n' "$all_history_bytes"
  printf '  "head": {"files": %s, "tracked_bytes": %s}' "$head_files" "$head_bytes"
  if [[ "$DETAIL" == true ]]; then
    printf ',\n  "branches": ['
    for i in "${!branch_names[@]}"; do
      [[ $i -gt 0 ]] && printf ','
      printf '\n    {"name": %s, "ref": %s, "current": %s, "history_bytes": %s, "files": %s, "tracked_bytes": %s}' \
        "$(json_str "${branch_names[$i]}")" "$(json_str "${branch_refs[$i]}")" \
        "${branch_current[$i]}" "${branch_history[$i]}" \
        "${branch_files[$i]}" "${branch_tracked[$i]}"
    done
    [[ ${#branch_names[@]} -gt 0 ]] && printf '\n  '
    printf ']'
  fi
  printf '\n}\n'
  exit 0
fi

github_human="unavailable"
[[ -n "$github_kb" ]] && github_human="$(human $((github_kb * 1024))) (${github_kb}KB)"

printf '%-36s %s\n' "Local working directory"            "$(human "$local_dir_bytes")"
printf '%-36s %s\n' "GitHub (all branches, full history)" "$github_human"
printf '%-36s %s\n' "Local .git"                         "$(human "$git_dir_bytes")"
printf '%-36s %s\n' "History of all refs (packed)"       "$(human "$all_history_bytes")"
printf '%-36s %s\n' "Tracked files at HEAD (${head_files} files)" "$(human "$head_bytes")"

if [[ "$DETAIL" == true ]]; then
  width=6
  for name in "${branch_names[@]}"; do
    (( ${#name} > width )) && width=${#name}
  done

  printf '\n  %-*s  %10s  %8s  %10s\n' "$width" "BRANCH" "HISTORY" "FILES" "TRACKED"
  for i in "${!branch_names[@]}"; do
    mark=" "
    [[ "${branch_current[$i]}" == true ]] && mark="*"
    printf '%s %-*s  %10s  %8s  %10s\n' \
      "$mark" "$width" "${branch_names[$i]}" \
      "$(human "${branch_history[$i]}")" \
      "${branch_files[$i]}" \
      "$(human "${branch_tracked[$i]}")"
  done
fi
