#!/bin/bash
# Print small JPEG copies of the demo screenshots into the job log, base64
# encoded between markers. For reviewers (including agents) that can read the
# job log but can't download workflow artifacts. The full-size PNGs are in the
# uploaded artifact.
#
#   ci/previews.sh <artifacts-dir> [label]
#
# label goes in front of each preview's name, to tell devices apart.
set -euo pipefail
LABEL=${2:-}
TMP=$(mktemp -d)
for png in "$1"/*/screenshots/*.png; do
  [ -e "$png" ] || continue
  name=$(basename "$png" .png)
  sips -Z 720 -s format jpeg -s formatOptions 55 "$png" --out "$TMP/$name.jpg" >/dev/null
  echo "=== PREVIEW ${LABEL:+$LABEL-}$name ==="
  base64 -i "$TMP/$name.jpg"
  echo
  echo "=== END ==="
done
