#!/usr/bin/env bash
set -euo pipefail

# Generate THIRD_PARTY_LICENSES.txt across linux, darwin, and windows targets.
# Usage: bash scripts/generate-third-party-licenses.sh [output_path]

OUT_FILE="${1:-THIRD_PARTY_LICENSES.txt}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SAVE_DIR="$TMP_DIR/licenses"
REPORT_RAW="$TMP_DIR/report_raw.csv"
REPORT_SORTED="$TMP_DIR/report_sorted.csv"
MOD_VERSIONS="$TMP_DIR/mod_versions.txt"

go list -m -f '{{.Path}} {{.Version}}' all > "$MOD_VERSIONS"

: > "$REPORT_RAW"
for os in linux darwin windows; do
  GOOS="$os" GOARCH=amd64 go-licenses report . --ignore github.com/kotob-project/kotob 2>/dev/null >> "$REPORT_RAW" || true
  GOOS="$os" GOARCH=amd64 go-licenses save . --ignore github.com/kotob-project/kotob --save_path "$SAVE_DIR" --force 2>/dev/null || true
done

sort -u "$REPORT_RAW" > "$REPORT_SORTED"

lookup_version() {
  local pkg="$1"
  local best_mod=""
  local best_ver="unknown"
  while read -r mod ver; do
    [ -z "${ver:-}" ] && continue
    if [ "$pkg" = "$mod" ] || [[ "$pkg" == "$mod/"* ]]; then
      if [ "${#mod}" -gt "${#best_mod}" ]; then
        best_mod="$mod"
        best_ver="$ver"
      fi
    fi
  done < "$MOD_VERSIONS"
  echo "$best_ver"
}

{
  echo "THIRD-PARTY SOFTWARE NOTICES AND INFORMATION"
  echo "============================================"
  echo ""
  echo "kotob incorporates the following third-party open-source software components."
  echo "This file covers all dependencies linked into the release binaries across"
  echo "Linux, macOS, and Windows targets."
  echo ""
  echo "Summary of Third-Party Packages:"
  echo "--------------------------------"

  while IFS=',' read -r pkg url lic; do
    [ -z "$pkg" ] && continue
    ver="$(lookup_version "$pkg")"
    note=""
    if [ "$pkg" = "github.com/inconshreveable/mousetrap" ]; then
      note=" [Windows only]"
    fi
    echo "- ${pkg} (${ver}) - ${lic}${note}"
  done < "$REPORT_SORTED"
  echo "- Go Standard Library and Runtime (https://go.dev/LICENSE) - BSD-3-Clause"
  echo ""

  while IFS=',' read -r pkg url lic; do
    [ -z "$pkg" ] && continue
    ver="$(lookup_version "$pkg")"
    echo "================================================================================"
    echo "Package: ${pkg}"
    echo "Version: ${ver}"
    echo "License: ${lic}"
    echo "Source:  ${url}"
    echo "================================================================================"
    echo ""
    pkg_dir="$SAVE_DIR/$pkg"
    if [ -d "$pkg_dir" ]; then
      for f in "$pkg_dir"/*; do
        [ -f "$f" ] || continue
        echo "--- $(basename "$f") ---"
        cat "$f"
        echo ""
      done
    fi
  done < "$REPORT_SORTED"

  GO_LICENSE="$(go env GOROOT)/LICENSE"
  if [ -f "$GO_LICENSE" ]; then
    echo "================================================================================"
    echo "Package: Go Standard Library and Runtime"
    echo "License: BSD-3-Clause"
    echo "Source:  https://go.dev/LICENSE"
    echo "================================================================================"
    echo ""
    cat "$GO_LICENSE"
    echo ""
  fi
} > "$OUT_FILE"

echo "Generated $OUT_FILE"
