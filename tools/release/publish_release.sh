set -euo pipefail
cd dist
sha256sum -c SHA256SUMS-macos.txt
win="Junkyard-Heat-$VERSION-win64.zip"
mac="Junkyard-Heat-$VERSION-macos.zip"
test -s "$win" && test -s "$mac"
sha256sum "$win" "$mac" > SHA256SUMS.txt
sha256sum -c SHA256SUMS.txt
sed "s/@VERSION@/$VERSION/g" notes-template.md > notes.md
assets=("$win" "$mac" SHA256SUMS.txt)
if [ -f "Junkyard-Heat-$VERSION-Setup.exe" ]; then assets+=("Junkyard-Heat-$VERSION-Setup.exe"); fi
if gh release view "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  # A draft left by an earlier attempt is completed; a published release is never overwritten.
  if [ "$(gh release view "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" --json isDraft -q .isDraft)" != "true" ]; then
    echo "Release $GITHUB_REF_NAME is already published" >&2; exit 1
  fi
  gh release upload "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" --clobber "${assets[@]}"
  gh release edit "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" --draft=false --latest \
    --title "Junkyard Heat $VERSION" --notes-file notes.md
else
  gh release create "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" --verify-tag --latest \
    --title "Junkyard Heat $VERSION" --notes-file notes.md "${assets[@]}"
fi
