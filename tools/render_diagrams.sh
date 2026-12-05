#!/usr/bin/env bash
# Renders every docs/**/*.mmd to an .svg next to it (plain SVG text, no HTML, so it shows everywhere).
# Needs mmdc from @mermaid-js/mermaid-cli 11 (npm i -g @mermaid-js/mermaid-cli), or set MMDC to its path.
# Set CHROME to a Chrome binary to use it instead of Puppeteer's own browser, e.g.
#   CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" tools/render_diagrams.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mmdc=${MMDC:-mmdc}
args=(-c tools/mermaid.json -b white)
if [[ -n "${CHROME:-}" ]]; then
  pp=$(mktemp)
  printf '{"executablePath": "%s"}' "$CHROME" > "$pp"
  args+=(-p "$pp")
fi
find docs -name '*.mmd' -print0 | while IFS= read -r -d '' f; do
  "$mmdc" "${args[@]}" -i "$f" -o "${f%.mmd}.svg" >/dev/null
  echo "rendered ${f%.mmd}.svg"
done
