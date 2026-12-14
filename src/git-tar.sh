#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Author: Ryo Nakagami
# Revised: 2026-12-14
# Script: git-tar.sh
# Description:
#   Creates a gzipped tarball snapshot of a commit with `git archive`.
#   Every file is placed under a `<prefix>/` directory, and the archive is
#   named `<prefix>-<short-sha>.tar.gz`.
#
#   Steps:
#     1. Parse command-line options and the optional <commit-ish>.
#     2. Resolve <commit-ish> (default: HEAD) to a commit and its short SHA.
#     3. Default <prefix> to the repository root directory name.
#     4. Run `git archive --format=tar.gz --prefix=<prefix>/ -o <file>`.
#
# Options:
#    -p, --prefix <name>   Directory prefix inside the archive and file-name
#                          prefix (default: repository root directory name)
#    -h, --help            Show this help message
#
# Arguments:
#    <commit-ish>          Commit hash, branch, or tag to archive (default: HEAD)
#
# Usage:
#   git-tar.sh                    # => <repo>-<sha>.tar.gz from HEAD
#   git-tar.sh develop            # => <repo>-<sha>.tar.gz from develop
#   git-tar.sh -p myrepo a1b2c3d  # => myrepo-a1b2c3d.tar.gz
#
# Notes:
#   - Only committed content is archived; uncommitted changes are ignored.
#   - The archive is written to the current directory (when run as a git
#     alias, the directory you invoked `git tar` from).
#   - An existing file with the same name is overwritten.
# -----------------------------------------------------------------------------

set -euo pipefail

# ---- Load dependencies ----
# shellcheck source=lib/docstring.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/docstring.sh"

# ---- Process command line arguments ----
prefix=""
ref=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--prefix)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "Error: $1 requires a non-empty argument." >&2
        usage_helper "$0"
        exit 1
      fi
      prefix="$2"
      shift
      ;;
    -h|--help)
      usage_helper "$0"
      exit 0
      ;;
    -*)
      echo "Error: Unknown option $1" >&2
      usage_helper "$0"
      exit 1
      ;;
    *)
      if [[ -n "$ref" ]]; then
        echo "Error: only one <commit-ish> may be given." >&2
        usage_helper "$0"
        exit 1
      fi
      ref="$1"
      ;;
  esac
  shift
done
ref="${ref:-HEAD}"

# ---- Input Validation ----
if ! toplevel=$(git rev-parse --show-toplevel 2>/dev/null); then
  echo "Error: not inside a Git repository." >&2
  exit 1
fi

if ! commit=$(git rev-parse --verify --quiet "${ref}^{commit}"); then
  echo "Error: '$ref' does not resolve to a commit." >&2
  exit 1
fi
short_sha=$(git rev-parse --short "$commit")

# Strip trailing slashes; git archive needs exactly one at the end.
prefix="${prefix:-$(basename "$toplevel")}"
prefix="${prefix%"${prefix##*[!/]}"}"
if [[ -z "$prefix" || "$prefix" == */* ]]; then
  echo "Error: prefix must be a plain name without '/'." >&2
  exit 1
fi

# Git aliases (`!git-tar.sh`) run from the repo root; write to the caller's dir.
out_dir=$(cd "${GIT_PREFIX:-.}" && pwd)
output="${out_dir}/${prefix}-${short_sha}.tar.gz"

# ---- Execute ----
# Run from the root: inside a subdirectory, git archive only packs that subtree.
cd "$toplevel"
git archive --format=tar.gz --prefix="${prefix}/" -o "$output" "$commit"

echo "Created ${output} (${ref} @ ${short_sha}, prefix '${prefix}/')"
