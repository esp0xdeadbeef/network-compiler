#!/usr/bin/env bash
# GAMP-SCOPE: runner-only test dispatch; not SMT acceptance evidence.
# No GAMP-ID here: this file is shared by every FS-* entrypoint, and the
# entrypoint basename is the trace ID. A single test's ID in this header made
# the audit scheduler read every dispatched case as that one test.
set -euo pipefail

helper_path="$(readlink -f "${BASH_SOURCE[0]}")"
tests_root="$(cd "$(dirname "${helper_path}")/.." && pwd)"
repo_root="$(cd "${tests_root}/.." && pwd)"
trace_id="${1:-$(basename "$0" .sh)}"

[[ "${trace_id}" == FS-*-HDS-*-SDS-*-SMS-* ]] || {
  printf 'usage: %s <trace-id>\n' "$0" >&2
  exit 2
}

mapfile -t cases < <(find "${tests_root}/lib/${trace_id}" -maxdepth 1 \( -type f -o -type l \) -name '*.sh' -print | LC_ALL=C sort)
((${#cases[@]} > 0)) || {
  printf 'FAIL %s: no internal test cases found\n' "${trace_id}" >&2
  exit 1
}
for test_case in "${cases[@]}"; do
  SMS_TEST_REPO_ROOT="${repo_root}" SMS_TEST_TRACE_ID="${trace_id}" bash "${test_case}"
done
