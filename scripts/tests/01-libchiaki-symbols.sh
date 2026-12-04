#!/bin/bash
# libchiaki.a exports the functions Earshot calls.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/build/chiaki-install/lib/libchiaki.a"
[ -f "$LIB" ] || { echo "error: $LIB not found" >&2; exit 1; }
SYMS=$(nm -gU "$LIB" 2>/dev/null)
missing=0
for s in chiaki_lib_init chiaki_session_init chiaki_session_start chiaki_session_set_controller_state \
         chiaki_opus_decoder_init chiaki_regist_start chiaki_discovery_service_init chiaki_discovery_wakeup; do
  if echo "$SYMS" | grep -q "_$s\$"; then echo "found $s"; else echo "error: missing symbol $s" >&2; missing=1; fi
done
exit $missing
