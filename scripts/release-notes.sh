#!/bin/bash
set -euo pipefail

# Prints the release notes of a version as one HTML page for Sparkle's update window:
# that version's section of CHANGELOG.md, then the sections of the versions before it.
# Usage: ./scripts/release-notes.sh <version> [previous versions, default 3] > notes.html
#
# Handles the Markdown that CHANGELOG.md uses: "## version (date)", "### heading",
# "- item", paragraphs, **bold**, [links](url) and `code`. Lines with pictures are left
# out, and the page has no scripts, fonts or other resources: the update window is for
# reading, not for loading from the network.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
VERSION="${1:?Usage: release-notes.sh <version> [previous versions]}"
PREVIOUS="${2:-3}"
REPO_URL="https://github.com/adschfr/FineTune-Neo"

BODY="$(awk -v version="$VERSION" -v previous="$PREVIOUS" -v files="$REPO_URL/blob/main/" '
    function escape(s) {
        gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s)
        return s
    }
    function bold(s) {
        while (match(s, /\*\*[^*]+\*\*/))
            s = substr(s, 1, RSTART - 1) "<strong>" substr(s, RSTART + 2, RLENGTH - 4) "</strong>" substr(s, RSTART + RLENGTH)
        return s
    }
    function links(s,   out, pair, split_at, url) {
        out = ""
        while (match(s, /\[[^]]+\]\([^)]+\)/)) {
            pair = substr(s, RSTART + 1, RLENGTH - 2)
            split_at = index(pair, "](")
            url = substr(pair, split_at + 2)
            gsub(/"/, "\\&quot;", url)
            if (url !~ /^https?:/) url = files url
            out = out substr(s, 1, RSTART - 1) "<a href=\"" url "\">" substr(pair, 1, split_at - 1) "</a>"
            s = substr(s, RSTART + RLENGTH)
        }
        return out s
    }
    function inline(s,   out, start, len) {
        s = escape(s)
        out = ""
        while (match(s, /`[^`]+`/)) {
            # bold() and links() call match() too and overwrite RSTART and RLENGTH.
            start = RSTART; len = RLENGTH
            out = out links(bold(substr(s, 1, start - 1))) "<code>" substr(s, start + 1, len - 2) "</code>"
            s = substr(s, start + len)
        }
        return out links(bold(s))
    }
    function end_paragraph() {
        if (paragraph != "") print "<p>" inline(paragraph) "</p>"
        paragraph = ""
    }
    function end_item(   html) {
        if (item == "") return
        html = inline(item)
        # An item that opens with its title in bold gets the title on a line of its own.
        if (item ~ /^\*\*[^*]+\.\*\* /) sub(/^<strong>/, "<strong class=\"title\">", html)
        print "<li>" html "</li>"
        item = ""
    }
    function end_block() {
        end_paragraph()
        end_item()
        if (in_list) print "</ul>"
        in_list = 0
    }

    /^## / {
        if (printing) { end_block(); print "</section>" }
        if ($2 == version) found = 1
        else if (found) older++
        printing = found && older <= previous
        if (printing) {
            level = older ? "h2" : "h1"
            date = $3
            gsub(/[()]/, "", date)
            print "<section>"
            print "<header><" level ">" escape($2) "</" level ">" (date == "" ? "" : "<time>" escape(date) "</time>") "</header>"
        }
        next
    }
    !printing || /<picture>|<img / { next }
    /^### / { end_block(); print "<h3>" inline(substr($0, 5)) "</h3>"; next }
    /^- / {
        end_paragraph()
        end_item()
        if (!in_list) print "<ul>"
        in_list = 1
        item = substr($0, 3)
        next
    }
    /^[ \t]*$/ { end_block(); next }
    item != "" && /^[ \t]/ { sub(/^[ \t]+/, ""); item = item " " $0; next }
    { if (in_list) end_block(); paragraph = (paragraph == "" ? "" : paragraph " ") $0 }
    END { if (printing) { end_block(); print "</section>" } }
' "$PROJECT_DIR/CHANGELOG.md")"

if [ -z "$BODY" ]; then
    echo "CHANGELOG.md has no section for $VERSION." >&2
    exit 1
fi

cat <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>FineTune Neo $VERSION</title>
<style>
:root {
  color-scheme: light dark;
  --paper: oklch(0.975 0.006 95);
  --ink: oklch(0.22 0.012 270);
  --ink-2: oklch(0.36 0.012 270);
  --muted: oklch(0.46 0.012 270);
  --rule: oklch(0.86 0.008 95);
}
@media (prefers-color-scheme: dark) {
  :root {
    --paper: oklch(0.19 0.008 270);
    --ink: oklch(0.95 0.008 95);
    --ink-2: oklch(0.86 0.008 95);
    --muted: oklch(0.72 0.008 95);
    --rule: oklch(0.33 0.008 270);
  }
}
html { background: var(--paper); }
body { margin: 0; padding: 20px 24px 24px; max-width: 640px; color: var(--ink-2); font: 13px/1.5 -apple-system, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
section + section, footer { margin-top: 28px; padding-top: 20px; border-top: 1px solid var(--rule); }
header { display: flex; align-items: baseline; justify-content: space-between; gap: 12px; }
h1, h2, h3 { margin: 0; color: var(--ink); font-weight: 600; }
h1 { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; line-height: 1.1; }
h2 { font-size: 17px; letter-spacing: -0.01em; }
h3 { margin-top: 20px; font-size: 15px; }
time, footer { font-size: 12px; color: var(--muted); font-variant-numeric: tabular-nums; }
p { margin: 8px 0 0; }
ul { margin: 8px 0 0; padding: 0; list-style: none; }
li { padding: 10px 0; border-top: 1px solid var(--rule); }
strong { font-weight: 600; color: var(--ink); }
.title { display: block; }
code { font: 0.92em ui-monospace, Menlo, monospace; }
/* Sparkle's own sheet colours links in dark mode; these selectors outrank it. */
a:link, a:visited, a:link:active { color: inherit; text-decoration-thickness: 1px; text-underline-offset: 0.18em; }
</style>
</head>
<body>
$BODY
<footer><a href="$REPO_URL/blob/main/CHANGELOG.md">Full changelog on GitHub</a></footer>
</body>
</html>
HTML
