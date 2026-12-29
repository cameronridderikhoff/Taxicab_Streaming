#!/usr/bin/env bash
# Emit Markdown release notes for the current ref (tag build or main).
set -euo pipefail

OUT="${1:-release-notes.md}"
REF="${BUILD_SOURCEVERSION:-HEAD}"
TAG="${BUILD_SOURCEBRANCHNAME:-}"

if [[ "${BUILD_SOURCEBRANCH:-}" == refs/tags/* ]]; then
  TAG="${BUILD_SOURCEBRANCH#refs/tags/}"
  PREV="$(git describe --tags --abbrev=0 "${TAG}^" 2>/dev/null || echo "")"
  if [[ -n "${PREV}" ]]; then
    RANGE="${PREV}..${TAG}"
  else
    RANGE="${TAG}"
  fi
  TITLE="# Release ${TAG}"
else
  TITLE="# Build notes (${REF:0:7})"
  RANGE="HEAD~20..HEAD"
fi

{
  echo "${TITLE}"
  echo
  echo "Generated: $(date -u +"%Y-%m-%d %H:%M UTC")"
  echo
  echo "## Changes"
  echo
  git log "${RANGE}" --pretty=format:'- %s (%h)' --no-merges || true
  echo
} >"${OUT}"

echo "Wrote ${OUT}"