#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Author: Ryo Nakagami
# Revised: 2026-12-15
# Script: git-command-list.sh
# Description:
#   Lists the git aliases defined in gitconfig/regmonkey.gitconfig, grouped
#   and described in the style of `git help`.
#
#   Steps:
#     1. Parse command-line options.
#     2. Locate regmonkey.gitconfig relative to this script.
#     3. Read the [alias] section: `# @group: <title>` lines start a group,
#        and a trailing `# <text>` on an alias line is its description.
#     4. Print the aliases group by group with aligned descriptions.
#
# Options:
#    -h, --help   Show this help message
#
# Usage:
#   git-command-list.sh
#   git command-list
#
# Notes:
#   - Shows what regmonkey.gitconfig defines, whether or not it is included
#     from ~/.gitconfig.
#   - Aliases without a trailing description are listed with an empty one.
# -----------------------------------------------------------------------------

set -euo pipefail

# ---- Load dependencies ----
# shellcheck source=lib/docstring.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/docstring.sh"

# ---- Process command line arguments ----
while [[ $# -gt 0 ]]; do
  case "$1" in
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
config="$(cd "$(dirname "${BASH_SOURCE[0]}")/../gitconfig" 2>/dev/null && pwd)/regmonkey.gitconfig"
if [[ ! -r "$config" ]]; then
  echo "Error: cannot read regmonkey.gitconfig next to this script." >&2
  exit 1
fi

# ---- Output ----
cat <<'EOF'
usage: git <command> [<args>]

These are the regmonkey-gitcommand aliases, grouped by situation:
EOF

awk '
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }

  # Track the current section; only [alias] is listed.
  /^[ \t]*\[/ {
    section = $0
    gsub(/[][ \t]/, "", section)
    in_alias = (tolower(section) == "alias")
    next
  }
  !in_alias { next }

  /^[ \t]*#[ \t]*@group:/ {
    title = $0
    sub(/^[ \t]*#[ \t]*@group:/, "", title)
    groups[++ngroups] = trim(title)
    next
  }

  /^[ \t]*[#;]/ || /^[ \t]*$/ { next }

  /=/ {
    eq = index($0, "=")
    name = trim(substr($0, 1, eq - 1))
    rest = trim(substr($0, eq + 1))

    # Skip past a quoted value so a "#" inside it is not taken as a comment.
    if (substr(rest, 1, 1) == "\"") {
      close_at = index(substr(rest, 2), "\"")
      rest = (close_at > 0) ? substr(rest, close_at + 2) : ""
    }
    desc = ""
    hash = match(rest, /[#;]/)
    if (hash > 0) desc = trim(substr(rest, hash + 1))

    if (ngroups == 0) groups[++ngroups] = "other"
    n = ++count[ngroups]
    names[ngroups, n] = name
    descs[ngroups, n] = desc
    if (length(name) > width) width = length(name)
  }

  END {
    fmt = "   %-" width "s   %s\n"
    for (g = 1; g <= ngroups; g++) {
      if (count[g] == 0) continue
      printf "\n%s\n", groups[g]
      for (i = 1; i <= count[g]; i++)
        printf fmt, names[g, i], descs[g, i]
    }
  }
' "$config"

cat <<EOF

See 'git <command> -h' for the options of a command, and
docs/wiki.md for full documentation with plain-git equivalents.
Aliases are defined in: $config
EOF
