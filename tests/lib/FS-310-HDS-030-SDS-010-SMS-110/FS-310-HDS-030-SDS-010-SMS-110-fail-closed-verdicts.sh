#!/usr/bin/env bash
# GAMP-ID: RTM-GUARD-COMP-FS-310-HDS-030-SDS-010-SMS-110-FAIL-CLOSED-VERDICTS-001
# GAMP-SCOPE: construction-test
#
# Fail-closed verdicts in the compiler.
#
# The compiler decides whether a relation is treated as permitting traffic before
# it produces anything downstream: lib/correctness/policy/relations/guards.nix
# and lib/stages/validate-overlay-model.nix both tested
#
#   (relation.action or null) == "allow"
#
# That was already fail-closed for an absent action, but it recognised only one
# of the two permissive spellings. A relation that said "accept" was invisible to
# the compiler while the renderers accepted it, so the same contract compiled
# differently from how it rendered.
#
# One mapping now, lib/verdicts.nix: "allow" and "accept" permit, and anything
# else -- absent, empty, unknown -- denies.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
fail() {
  echo "FAIL compiler-fail-closed-verdicts: $*" >&2
  exit 1
}

nix eval --impure --json --expr "
  let v = import ${repo_root}/lib/verdicts.nix; in {
    allow = v.permits \"allow\";
    accept = v.permits \"accept\";
    absent = v.permits null;
    garbage = v.permits \"permit\";
    relAbsent = v.relationPermits { };
    relAccept = v.relationPermits { action = \"accept\"; };
  }
" > /tmp/compiler-verdicts.json || fail "could not evaluate the verdict mapping"

python3 - /tmp/compiler-verdicts.json <<'PYCHECK' || fail "the verdict mapping is not fail closed"
import json, sys
d = json.load(open(sys.argv[1]))
expected = {"allow": True, "accept": True, "absent": False, "garbage": False,
            "relAbsent": False, "relAccept": True}
bad = {k: (v, expected[k]) for k, v in d.items() if v != expected[k]}
if bad:
    for k, (got, want) in bad.items(): print(f"  {k}: {got}, expected {want}", file=sys.stderr)
    raise SystemExit(1)
PYCHECK

# No stage may decide the verdict itself again.
own_verdict="$(
  grep -rn --include='*.nix' -E 'action\(( or| else)?[[:space:]]*"[a-z]+"\)?[[:space:]]*==[[:space:]]*"allow"' "${repo_root}/lib" || true
)"
if [[ -n "${own_verdict}" ]]; then
  echo "${own_verdict}" >&2
  fail "a compiler stage decides the verdict inline instead of using verdicts.nix"
fi

echo "PASS compiler-fail-closed-verdicts: allow/accept permit, absent and unknown deny, one mapping"
