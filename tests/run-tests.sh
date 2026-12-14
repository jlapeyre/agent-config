#!/usr/bin/env bash
# Run shellcheck and every tests/test-*.sh. Exit non-zero on any failure.
cd "$(dirname -- "$0")/.." || exit 2
rc=0
if command -v shellcheck >/dev/null; then
  shellcheck -x -P SCRIPTDIR install.sh bin/* hooks/* lib/*.sh tests/*.sh && echo "shellcheck: clean" || rc=1
fi
for t in tests/test-*.sh; do bash "$t" || rc=1; done
[ $rc = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $rc
