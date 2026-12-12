#!/usr/bin/env bash
# Retakes the README screenshots (docs/screenshots/*.png, 540x1169) from the
# demo build. Needs: flutter build web --release -t tool/screenshot_main.dart
#   --output build/screenshot_web; a static server for it on 127.0.0.1:5173;
#   headless Chrome with --remote-debugging-port=9333.
# Tap points are CSS pixels in a 360x779 viewport. A tap leaves a hover
# highlight, so each flow ends by tapping a plain label.
set -euo pipefail
cd "$(dirname "$0")/.."
url=http://127.0.0.1:5173
plan=$(mktemp)
trap 'rm -f "$plan"' EXIT
shoot() { # name query steps
  printf '{"url":"%s/?%s","steps":[["wait",6000]%s,["wait",900],["shot","docs/screenshots/%s.png"]]}' \
    "$url" "$2" "$3" "$1" > "$plan"
  node tool/screenshot_flow.mjs "$plan"
}
add=',["tap",180,191],["wait",800],["tap",120,539],["wait",800],["tap",180,291],["type","1200"],["tap",180,414],["type","Cab to the airport"]'
split=',["tap",180,110],["type","Team dinner"],["tap",180,205],["type","1800"],["tap",180,485],["tap",180,424],["tap",180,363],["tap",180,313]'
shoot dashboard-light 'theme=light' ''
shoot dashboard-dark 'theme=dark' ''
shoot people-light 'theme=light&screen=people' ''
shoot person-light 'theme=light&screen=person' ''
shoot person-dark 'theme=dark&screen=person' ''
shoot add-debt-dark 'theme=dark&screen=add' "$add"
shoot split-light 'theme=light&screen=split' "$split"
shoot split-dark 'theme=dark&screen=split' "$split"
