#!/bin/zsh
# Renders the Soft 2 gallery (every token, the type, the ledge parts, the character) to <out>/soft2-gallery-light.png
# and -dark.png. Compiles only the Soft 2 files with a tiny main; never builds or installs the app, never reads data/.
#   zsh tests/render_soft2_gallery.sh [out]      (default app/build/soft2-gallery)
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p app/build
out=${1:-app/build/soft2-gallery}
swiftc -swift-version 5 -parse-as-library -target arm64-apple-macosx15.0 \
  app/Soft2Rules.swift app/Soft2.swift app/Soft2Char.swift app/Soft2Entity.swift app/Soft2Gallery.swift tests/soft2_gallery_render.swift \
  -o app/build/soft2-gallery-render
app/build/soft2-gallery-render "$out"
