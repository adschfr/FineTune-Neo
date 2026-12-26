#!/bin/bash
set -euo pipefail

# ./scripts/release-notes.sh <version> [previous versions] [sparkle|web]
# Use Unreleased for a local preview. Regenerate changelog.html in gh-pages
# with the dated version and the web target when preparing the release.
# In CHANGELOG.md, ### is a category, #### its headline and ##### extra details.
# Only the newest version gets illustrations. Archives keep their text and links.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
VERSION="${1:?Usage: release-notes.sh <version> [previous versions] [sparkle|web]}"
PREVIOUS="${2:-3}"
TARGET="${3:-sparkle}"
NOTES="$SCRIPT_DIR/notes"
REPO_URL="https://github.com/adschfr/FineTune-Neo"
NOTES_VERSION="$VERSION"
if [[ "$VERSION" == Unreleased ]]; then
    NOTES_VERSION="$(tr -d '[:space:]' < "$PROJECT_DIR/VERSION")"
fi
[[ "$TARGET" == sparkle || "$TARGET" == web ]] || { echo "Unknown format: $TARGET" >&2; exit 1; }
[[ "$NOTES_VERSION" =~ ^[0-9]+[.][0-9]+[.][0-9]+(-fork[.][0-9]+)?$ && "$PREVIOUS" =~ ^[0-9]+$ ]] || {
    echo "Invalid version or count: $NOTES_VERSION $PREVIOUS" >&2; exit 1; }

BODY="$(awk -v version="$VERSION" -v display="$NOTES_VERSION" -v previous="$PREVIOUS" \
    -v target="$TARGET" \
    -v assets="$NOTES" -v files="$REPO_URL/blob/main/" '
    BEGIN { web = (target == "web") }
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

    function asset(name,   path,line,result) {
        path = assets "/" name
        while ((result = getline line < path) > 0) print line
        close(path)
        if (result < 0) {
            print "Cannot read " path > "/dev/stderr"
            exit 1
        }
    }
    # Pictures are embedded, so the update window does not load anything.
    function data(name, type,   command,line,out) {
        command = "base64 -i \"" assets "/" name "\""
        while ((command | getline line) > 0) out = out line
        if (close(command) != 0 || out == "") { print "Cannot read " name > "/dev/stderr"; exit 1 }
        return "data:image/" type ";base64," out
    }
    function picture(name, class, width, height, alt) {
        return "<picture><source media=\"(prefers-color-scheme: dark)\" srcset=\"" data(name "-dark.jpg", "jpeg") \
            "\"><img class=\"shot " class "\" width=\"" width "\" height=\"" height "\" src=\"" data(name "-light.jpg", "jpeg") "\" alt=\"" alt "\"></picture>"
    }
    function flush_heading() {
        if (pending) print "<h2>" escape(category) "</h2>"
        pending = 0
    }
    function finish_topic() {
        flush_heading()
        end_block()
        if (expanded) print "</details>"
        if (category != "") print "</section>"
        expanded = 0
        category = ""
    }
    function finish_version() {
        finish_topic()
        if (older) print "</details>"
    }
    /^## / {
        if (printing) finish_version()
        if ($2 == version) found = 1
        else if (found) older++
        printing = found && older <= previous
        if (!printing) next
        date = $3
        gsub(/[()]/, "", date)
        stamp = date == "" ? "" : "<time>" escape(date) "</time>"
        if (older) {
            print "<details class=\"past\"><summary>" escape($2) " " stamp "</summary>"
        } else {
            # Sparkle focuses the first focusable element. The heading keeps the page at the top.
            print "<header><h1" (web ? "" : " tabindex=\"0\"") ">" escape(display) "</h1>"
            if (stamp != "") print stamp
            count = split("10 20 12 35 50 21 59 96 55 33 66 95 54 30 17 45 31 15 8 19 9", heights, " ")
            print "<div aria-hidden=\"true\" class=\"bars\">"
            for (i = 1; i <= count; i++) printf "<i style=\"height:%d%%\"></i>", heights[i]
            print "</div>"
            print "</header>"
        }
        next
    }
    !printing || /<picture>|<img / { next }
    /^### / {
        finish_topic()
        name = substr($0, 5)
        if (!older && name ~ /^(Added|Improved|Fixed|Performance)$/) {
            pending = 1
            category = name
            print "<section id=\"" tolower(name) "\">"
        } else print "<h3>" inline(name) "</h3>"
        next
    }
    /^#### / {
        end_block()
        if (expanded) print "</details>"
        expanded = 0
        if (pending) {
            print "<h2><span class=\"tag " tolower(category) "\">" escape(category) "</span>" inline(substr($0, 6)) "</h2>"
            pending = 0
        } else print "<h4>" inline(substr($0, 6)) "</h4>"
        next
    }
    NF { flush_heading() }
    /^##### / {
        end_block()
        if (expanded) print "</details>"
        print (web && !older && category != "Added" ? "<details open>" : "<details>") "<summary>" inline(substr($0, 7)) "</summary>"
        expanded = 1
        next
    }
    /^---$/ { finish_topic(); print "<hr>"; next }
    /^<!-- / {
        end_block()
        if (older) next
        if ($2 == "device-order") asset("devices.html")
        if ($2 == "german")
            print picture("german", "", 510, 200, "The pop-up in German, with Studiokopfhörer under Gekoppelt and the EQ of Musik set to Klare Stimmen.")
        if ($2 == "share-app-audio")
            print picture("share-app-audio", "hud", 300, 72, "Message from Neo: Safari, shared through BlackHole 2ch.")
        if ($2 == "update-dot")
            print "<img class=\"shot\" width=\"205\" height=\"38\" src=\"" data("update-dot.png", "png") "\" alt=\"Neo in the menu bar with a blue dot.\">"
        if ($2 == "meter-peak") {
            print "<div class=\"compare\"><div>Before" picture("meter-peak-before", "row-shot", 208, 70, "An orange bar stays near the top of the meter.") "</div>"
            print "<div>Now" picture("meter-peak-after", "row-shot", 208, 70, "Only the lowest bar of the meter is lit.") "</div></div>"
            print "<p class=\"caption\">Both four seconds after the same loud sound.</p>"
        }
        if ($2 == "audio-report" && web)
            print "<img class=\"report\" src=\"audio-report-" display ".png\" alt=\"Example report showing Bluetooth headphones at 48 kHz and recent audio overloads.\">"
        if ($2 == "meter-timers") {
            if (web) {
                print "<label class=\"scale\"><span><output>6</output> visible meters</span><input type=\"range\" min=\"2\" max=\"12\" value=\"6\"></label>"
            }
            print "<div class=\"timers\">Before <b><i></i><i></i><i></i><i></i><i></i><i></i></b> → Now <b><i></i></b></div>"
        }
        next
    }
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
    END { if (printing) finish_version() }
' "$PROJECT_DIR/CHANGELOG.md")"

if [ -z "$BODY" ]; then
    echo "CHANGELOG.md has no section for $VERSION." >&2
    exit 1
fi

cat <<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>FineTune Neo $NOTES_VERSION · Changelog</title>
<style>
HTML
cat "$NOTES/notes.css"
if [[ "$TARGET" == web ]]; then cat "$NOTES/web.css"; fi
echo '</style></head><body>'
if [[ "$TARGET" == web ]]; then
    echo '<div class="brand"><a href="index.html"><img src="icon.png" alt="">FineTune Neo</a> Changelog <a href="https://github.com/adschfr/FineTune-Neo">GitHub ↗</a></div>'
fi
cat <<HTML
<main>
$BODY
<footer><a href="$REPO_URL/blob/main/CHANGELOG.md">Full changelog on GitHub</a></footer>
</main>
HTML
if [[ "$TARGET" == web ]]; then
    echo '<script>'
    cat "$NOTES/web.js"
    echo '</script>'
fi
echo '</body></html>'
