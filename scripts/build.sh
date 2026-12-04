#!/bin/bash
# Full build: private tools + submodules, native libraries, then the app.
# Output: build/Earshot.app. Needs only Apple's Command Line Tools.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
"$HERE/bootstrap.sh"
"$HERE/build-chiaki.sh"
"$HERE/build-app.sh"
