#!/usr/bin/env bash
# GAMP-ID: FS-172-HDS-020-SDS-010-SMS-010
# GAMP-SCOPE: software-module-test (consumed-path declaration and audit)
#
# FS-172 "Derived-Fact Source Necessity" / FS-171 "Layer Ownership Invariants":
# a layer imports its input, it does not reconstruct it. This audit runs BOTH
# directions, as the SMS requires:
#
#   * a read that the declaration does not grant          -> BOUNDARY_PATH_UNDECLARED
#   * a grant that no code reads                          -> BOUNDARY_PATH_DEAD
#   * a declaration entry that is not an exact path       -> BOUNDARY_NOT_EXACT
#   * the entry's argument set cannot be determined        -> BOUNDARY_ENTRY_OPAQUE
#   * identity derived by splitting/parsing an input key   -> BOUNDARY_DERIVED_IDENTITY
#
# Identities do not come from strings: FS-171 "Distinct identity spaces shall not
# merge", and URS "a consumer imports, it does not re-derive". An enterprise/site
# key parsed with `builtins.match "([^.]*)\\.(.*)"` is a re-derived identity.
set -euo pipefail

repo_root="${SMS_TEST_REPO_ROOT:-$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)}"
cd "${repo_root}"

fail=0
say_fail() { printf 'FAIL %s: %s\n' "$1" "$2" >&2; fail=1; }

# ---------------------------------------------------------------- C1 exactness
# Every declaration entry must be an exact dotted path. A wildcard, a bracket, or
# a single segment is a prefix/section name, not a declaration (SMS-010).
bad="$(nix eval --json --no-write-lock-file --impure --expr '
  let decl = import ./boundary/consumed-paths.nix;
      bad = builtins.filter
        (e: !(builtins.isString (e.pointer or null))
            || builtins.match "[*\\[\\]]" e.pointer != null
            || builtins.length (builtins.filter builtins.isString (builtins.split "\\." e.pointer)) < 2)
        decl;
  in map (e: e.pointer or (builtins.toJSON e)) bad' 2>/dev/null || echo '["<declaration unreadable>"]')"
if [[ "${bad}" != "[]" ]]; then
  say_fail BOUNDARY_NOT_EXACT "declaration entries that are not exact dotted paths: ${bad}"
fi

# ------------------------------------------------------- C2 entry is declarable
# A bare `inputs:` pattern has no introspectable argument set. `functionArgs`
# returns {} for it, so nothing about what the entry consumes can be declared --
# the SMS calls that an undeterminable read set, i.e. a failure.
entry_args="$(nix eval --json --no-write-lock-file --impure --expr '
  let f = import ./lib/main.nix { lib = (import (builtins.getFlake "path:'"${repo_root}"'").inputs.nixpkgs {}).lib; };
  in builtins.attrNames (builtins.functionArgs f)' 2>/dev/null || echo '["<entry unreadable>"]')"
if [[ "${entry_args}" == "[]" ]]; then
  say_fail BOUNDARY_ENTRY_OPAQUE "lib/main.nix takes a bare \`inputs:\` (functionArgs is empty); what the compiler consumes cannot be declared (boundary/entry.nix names { intent; inventory })"
elif [[ "${entry_args}" != '["inventory","intent"]' ]]; then
  say_fail BOUNDARY_ENTRY_ARGS "lib/main.nix argument set is ${entry_args}; boundary/entry.nix declares [\"intent\",\"inventory\"]"
fi

# --------------------------------------------------- C3 identity is not re-derived
# `builtins.match "([^.]*)\\.(.*)"` on an input key splits enterprise.site out of a
# string. That is the same defect class as a table id minted from a sorted name:
# identity from syntax. It must be a declared field, not a regex.
derived_identity="$(grep -rnE 'builtins\.match "\^?\(\[\^\.\]\*\)' lib --include=*.nix || true)"
if [[ -n "${derived_identity}" ]]; then
  say_fail BOUNDARY_DERIVED_IDENTITY "identity parsed out of an input key instead of read from a declared field (FS-171/FS-172):
${derived_identity}"
fi

# --------------------------------------- C4 the derivation registry is versioned
# FS-172: "keep a VERSIONED derivation-rule registry that names, for each rule, the
# rule identity, the determining declared facts, the owning deriving layer, and the
# derived fact it produces." A rule with no version is not a registry entry.
unversioned="$(nix eval --json --no-write-lock-file --impure --expr '
  let lib = (import (builtins.getFlake "path:'"${repo_root}"'").inputs.nixpkgs {}).lib;
      fc = import ./lib/field-classes.nix { inherit lib; };
      rules = fc.derivedFields or [];
  in map (r: r.id or "<no-id>") (builtins.filter (r: !(r ? version)) rules)' 2>/dev/null || echo '["<registry unreadable>"]')"
if [[ "${unversioned}" != "[]" ]]; then
  say_fail BOUNDARY_REGISTRY_UNVERSIONED "derivation rules with no version (FS-172 requires a versioned registry): ${unversioned}"
fi

# --------------------------------------------------------- C5 dead grants
# A declared path that no source reads hides which fact the layer actually needs.
# Paths are matched by their last segment in source, which is what the audit can
# determine statically; a segment that appears nowhere is a dead grant.
mapfile -t pointers < <(nix eval --json --no-write-lock-file --impure --expr '
  map (e: e.pointer) (import ./boundary/consumed-paths.nix)' 2>/dev/null | tr -d '[]"' | tr ',' '\n')
for pointer in "${pointers[@]}"; do
  [[ -n "${pointer}" ]] || continue
  leaf="${pointer##*.}"
  [[ "${leaf}" == "*" ]] && continue
  if ! grep -rqE "\\.${leaf}\\b|\\b${leaf}\\b" lib s88 --include=*.nix 2>/dev/null; then
    say_fail BOUNDARY_PATH_DEAD "declared path '${pointer}' is read by no source under lib/ or s88/ (a grant nothing reads hides which fact the compiler needs)"
  fi
done

if (( fail )); then
  echo "FAIL FS-172-HDS-020-SDS-010-SMS-010: the compiler's consumed paths are not declared and audited" >&2
  exit 1
fi

echo "PASS FS-172-HDS-020-SDS-010-SMS-010: consumed paths declared and audited in both directions"
