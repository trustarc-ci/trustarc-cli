#!/usr/bin/env bash
#
# Regenerate the SHA-256 manifest and the pinned ref in install.sh for a release.
#
# Usage: scripts/update-manifest.sh <release-tag>
#   e.g. scripts/update-manifest.sh cli-2026.12.1
#
# This recomputes the checksums of every file the installer fetches at runtime
# (the sourced modules, the AGP/Kotlin data file, and the boilerplate templates)
# and writes them, plus PINNED_REF, into install.sh. Run it whenever any of those
# files change, then commit, merge, and tag the release commit.
set -euo pipefail

TAG="${1:-}"
if [ -z "$TAG" ]; then
    echo "Usage: $0 <release-tag>   e.g. $0 cli-2026.12.1" >&2
    exit 1
fi
# Validate the tag before it reaches sed below (a '|' or other metachar would break
# the substitution and leave a stale state).
if ! [[ "$TAG" =~ ^cli-[0-9]{4}\.[0-9]+\.[0-9]+$ ]]; then
    echo "Error: tag must look like cli-YYYY.M.N (e.g. cli-2026.12.1); got '$TAG'." >&2
    exit 1
fi

cd "$(dirname "$0")/.."
INSTALL_SH="install.sh"

# Every file the installer downloads at runtime and must pin + verify.
# Mirrors the load_module list in install.sh and the boilerplate template names in
# lib/*.sh; keep all three in sync, a missing entry here aborts the install.
FILES=(
    lib/utils.sh
    lib/platform.sh
    lib/github.sh
    lib/download.sh
    lib/ios.sh
    lib/android.sh
    lib/react.sh
    lib/flutter.sh
    lib/menu.sh
    lib/agp-kotlin-compatibility.json
    TrustArcConsentImpl.kt
    TrustArcConsentImpl.swift
    TrustArcConsentImpl.dart
    TrustArcConsentImpl.js
    TrustArcConsentImpl.ts
)

# Checksums must reflect committed content, not local edits, so the manifest matches
# the commit that eventually gets tagged. Refuse to run on a dirty tree for these files.
if command -v git >/dev/null 2>&1 && git rev-parse --git-dir >/dev/null 2>&1; then
    if ! git diff --quiet HEAD -- "${FILES[@]}"; then
        echo "Error: uncommitted changes in tracked files. Commit them first so the manifest matches the release commit." >&2
        exit 1
    fi
fi

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        echo "Error: neither sha256sum nor shasum is available." >&2
        exit 1
    fi
}

manifest=""
for f in "${FILES[@]}"; do
    if [ ! -f "$f" ]; then
        echo "Error: expected file missing: $f" >&2
        exit 1
    fi
    manifest+="$(sha256_of "$f")  ${f}"$'\n'
done

begin_ln="$(grep -n '# BEGIN SHA256 MANIFEST' "$INSTALL_SH" | head -1 | cut -d: -f1)"
end_ln="$(grep -n '# END SHA256 MANIFEST' "$INSTALL_SH" | head -1 | cut -d: -f1)"
if [ -z "$begin_ln" ] || [ -z "$end_ln" ]; then
    echo "Error: could not find the SHA256 manifest markers in $INSTALL_SH." >&2
    exit 1
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
{
    # Everything up to and including the BEGIN marker, with PINNED_REF repinned.
    sed -n "1,${begin_ln}p" "$INSTALL_SH" | sed "s|^PINNED_REF=\".*\"|PINNED_REF=\"${TAG}\"|"
    # Freshly generated manifest body.
    printf 'EXPECTED_SHA256="$(cat <<'\''SHA256_MANIFEST'\''\n'
    printf '%s' "$manifest"
    printf 'SHA256_MANIFEST\n)"\n'
    # From the END marker to EOF.
    sed -n "${end_ln},\$p" "$INSTALL_SH"
} > "$tmp"
# Write into the existing file so its mode (including the execute bit) is preserved.
# A plain `mv` would replace install.sh with mktemp's 0600 file and strip +x.
cat "$tmp" > "$INSTALL_SH"

echo "Updated ${INSTALL_SH}:"
echo "  PINNED_REF = ${TAG}"
echo "  manifest   = ${#FILES[@]} files"
echo
echo "Next steps to cut the release:"
echo "  1. Review the diff, commit install.sh (signed):"
echo "       git add install.sh && git commit -S -m \"Release ${TAG}\""
echo "  2. Open a PR, get it reviewed, and merge to main."
echo "  3. Tag the resulting commit (whose files match this manifest) and push it:"
echo "       git tag -s ${TAG} -m \"${TAG}\" <release-commit-sha>"
echo "       git push origin ${TAG}"
