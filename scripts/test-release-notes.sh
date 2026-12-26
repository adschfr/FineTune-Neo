#!/bin/bash
# Exercise the packaged format and the companion site without signing a release.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
mkdir scripts
ln -s "$HERE/notes" scripts/notes
cp "$HERE/release-notes.sh" scripts/
echo 2026.12.3 > VERSION
cat > CHANGELOG.md <<'MARKDOWN'
## Unreleased
### Added
#### Test & check
##### Details
- **Settings** and `<audio>`
<!-- audio-report -->
### Improved
#### Device order
<!-- device-order -->
<!-- german -->
<!-- share-app-audio -->
<!-- update-dot -->
<!-- meter-peak -->
### Performance
#### Timers
<!-- meter-timers -->
## 2026.12.2 (2026-12-13)
### Fixed
- [Earlier release](https://example.org)
## 2026.12.1 (2026-12-08)
Older notes.
MARKDOWN

./scripts/release-notes.sh Unreleased 1 > sparkle
./scripts/release-notes.sh Unreleased 1 web > web
for file in sparkle web; do
    grep -Eq '<h1[^>]*>2026.12.3</h1>' "$file"
    grep -q 'Test &amp; check' "$file"
    grep -q '<code>&lt;audio&gt;</code>' "$file"
    grep -q 'for="old">Before' "$file"
    grep -q 'for="new">Now' "$file"
    grep -q 'Earlier release' "$file"
    test "$(grep -Eo '(src|srcset)="data:image/(png|jpeg);base64,[A-Za-z0-9+/=]+"' "$file" | wc -l)" -eq 9
    if grep -Eq 'Older notes|<!--' "$file"; then exit 1; fi
done
grep -q '<h1 tabindex="0">' sparkle
if grep -Eiq '<script|<iframe| (src|srcset)="[^d]|url\(https?://' sparkle; then exit 1; fi
grep -q '<script>' web
grep -q 'audio-report-2026.12.3.png' web
grep -q 'type="range"' web
if ./scripts/release-notes.sh 2026.12.3 2>/dev/null; then exit 1; fi
sed -i.bak 's/^## Unreleased/## 2026.12.3 (2026-12-19)/' CHANGELOG.md
./scripts/release-notes.sh 2026.12.3 0 > dated
grep -q '<time>2026-12-19</time>' dated
if grep -q 'Earlier release' dated; then exit 1; fi
echo 'Release notes passed.'
