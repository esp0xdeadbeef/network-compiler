#!/usr/bin/env bash
# GAMP-ID: FS-173-HDS-010-SDS-010-SMS-010
# GAMP-SCOPE: software-module-test
#
# SPEC:   GAMP/SMS/FS-173-HDS-010-SDS-010-SMS-010.md
# OWNER:  network-compiler
# MODULE: the compiler row of the FS-173 layer boundary contract
#
# Both directions in one execution:
#   positive   the minimal valid intent compiles and every emitted behaviour
#              object carries exactly one resolving source-audit reference
#   negative 1 a bare WAN<->LAN intent is rejected with E_TOPO_MISSING_POLICY
#   negative 2 a downstream-class intent field is rejected with
#              E_INTENT_SOURCE_BOUNDARY_SIDE_CHANNEL
# Each negative must also emit no model artifact. A rejection for a different
# reason (missing tool, unreadable fixture) fails this case instead of passing
# it.
set -euo pipefail

repo_root="${SMS_TEST_REPO_ROOT:-$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)}"
case_dir="${repo_root}/tests/lib/FS-173-HDS-010-SDS-010-SMS-010"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

fail() {
  printf 'FAIL compiler-boundary: %s\n' "$*" >&2
  exit 1
}

system="$(nix eval --no-write-lock-file --impure --raw --expr 'builtins.currentSystem')"

compile_report() {
  local fixture="$1"
  nix eval --no-write-lock-file --impure --json --expr '
    let
      f = builtins.getFlake "path:'"${repo_root}"'";
      compiled = f.lib.compile "'"${system}"'" (import "'"${fixture}"'");
      site = compiled.sites.esp0xdeadbeef."site-a";
      declared = (import "'"${fixture}"'").esp0xdeadbeef."site-a";
      declaredTenantNames = map (p: p.name) (
        builtins.filter (p: (p.kind or null) == "tenant") (declared.ownership.prefixes or [ ])
      );
      contract = declared.communicationContract or { };
    in
    {
      inherit declaredTenantNames;
      declaredServiceNames = map (s: s.name) (contract.services or [ ]);
      declaredRelationIds = map (r: r.id) (contract.relations or [ ]);
      tenantNames = map (t: t.name) site.tenants;
      serviceNames = map (s: s.name) site.services;
      relationIds = map (r: r.source.id) site.relations;
      trafficPathRelationIds = map (p: p.relationId) site.trafficPaths;
      audit = site.sourceAudit.behavior;
      dns = {
        declaredIntent = builtins.hasAttr "recursiveDnsIntent" declared;
        bindings = site.dns.recursive.bindings;
        services = site.dns.recursive.services;
        localSharing = site.dns.localSharing;
      };
    }
  '
}

# --- positive control -------------------------------------------------------
report="${tmp_dir}/report.json"
if ! compile_report "${case_dir}/minimal-intent.nix" >"${report}" 2>"${tmp_dir}/positive.err"; then
  fail "the minimal valid intent did not compile:
$(cat "${tmp_dir}/positive.err")"
fi

jq -e '
  . as $r
  | ($r.tenantNames | length) > 0
  and ($r.serviceNames | length) > 0
  and ($r.relationIds | length) > 0
  and ($r.trafficPathRelationIds | length) > 0
' "${report}" >/dev/null || fail "the minimal valid intent emitted no behaviour objects, so the positive control proves nothing"

jq -e '
  .audit
  | all(.[];
      .authority == "network-compiler"
      and .sourceClass == "user-intent"
      and (.sourcePath | type) == "array"
      and (.sourcePath | length) > 0
      and (.outputPath | type) == "array"
      and (.outputPath | length) > 0
    )
' "${report}" >/dev/null || fail "a source-audit row is missing its authority, source class, source path, or output path"

# Exactly one audit row per emitted object, and no row for an object that was
# not emitted. Comparing only the totals would accept two rows for one object
# plus none for another, so compare the sorted output indices with 0..n-1.
jq -e '
  def audited_indices($root; $collection):
    [$root.audit[] | select(.outputPath[0] == $collection) | .outputPath[1]] | sort;
  . as $r
  | all(
      [
        [ "tenants", "tenantNames" ],
        [ "services", "serviceNames" ],
        [ "relations", "relationIds" ],
        [ "trafficPaths", "trafficPathRelationIds" ]
      ][];
      . as [$collection, $field]
      | audited_indices($r; $collection) == [range(0; ($r[$field] | length))]
    )
' "${report}" >/dev/null || fail "the source audit is not exactly one row per emitted object"

# A row is honest only when the emitted object and the source path name the
# same declared input object. Checking the source path membership alone would
# accept an invented or renamed tenant/service/traffic path as long as its row
# cited some declared name; checking the relation id alone would accept a row
# pointing at a different declared relation.
jq -e '
  . as $r
  | all($r.audit[] | select(.outputPath[0] == "tenants");
      . as $a | $a.outputPath[1] as $i
      | ($r.tenantNames[$i] == ($a.sourcePath | last))
        and (($r.declaredTenantNames | index($a.sourcePath | last)) != null))
  and all($r.audit[] | select(.outputPath[0] == "services");
      . as $a | $a.outputPath[1] as $i
      | ($r.serviceNames[$i] == ($a.sourcePath | last))
        and (($r.declaredServiceNames | index($a.sourcePath | last)) != null))
  and all($r.audit[] | select(.outputPath[0] == "trafficPaths");
      . as $a | $a.outputPath[1] as $i
      | ($r.trafficPathRelationIds[$i] == ($a.sourcePath | last))
        and (($r.declaredRelationIds | index($a.sourcePath | last)) != null))
  and all($r.audit[] | select(.outputPath[0] == "relations");
      . as $a | $a.outputPath[1] as $i | $a.sourcePath[2] as $s
      | ($r.relationIds[$i] == $r.declaredRelationIds[$s]))
' "${report}" >/dev/null || fail "a source-audit row does not name the input object it emitted"

# The other direction: every declared input object must be covered exactly
# once. Without this, dropping one of the two declared relations while keeping
# the other leaves the collection non-empty and the per-row checks green.
jq -e '
  . as $r
  | all($r.declaredTenantNames[];
      . as $n
      | ([$r.audit[] | select(.outputPath[0] == "tenants" and (.sourcePath | last) == $n)] | length) == 1)
  and all($r.declaredServiceNames[];
      . as $n
      | ([$r.audit[] | select(.outputPath[0] == "services" and (.sourcePath | last) == $n)] | length) == 1)
  and all(range(0; ($r.declaredRelationIds | length));
      . as $s
      | ([$r.audit[] | select(.outputPath[0] == "relations" and .sourcePath[2] == $s)] | length) == 1)
' "${report}" >/dev/null || fail "a declared input object has no exactly-one source-audit row"

# The DNS reference is honest in both directions: a declared intent is named,
# and an undeclared intent yields no invented DNS behaviour.
jq -e '
  . as $r
  | if $r.dns.declaredIntent then
      ([$r.audit[] | select(.outputPath == ["dns"] and .sourcePath == ["recursiveDnsIntent"])] | length) == 1
    else
      ($r.dns.bindings == [ ])
      and ($r.dns.services == [ ])
      and ($r.dns.localSharing == null)
      # No declared recursiveDnsIntent means there is no DNS behaviour object
      # to reference. A row here would invent a source that the intent never
      # carried; the audit must not claim user-intent authority for it.
      and ([$r.audit[] | select(.outputPath == ["dns"] and .sourcePath == ["recursiveDnsIntent"])] | length == 0)
    end
' "${report}" >/dev/null || fail "the DNS audit reference is not honest about the declared intent:
$(jq -c '{declaredIntent: .dns.declaredIntent, dnsRows: [.audit[] | select(.outputPath == ["dns"])]}' "${report}")"

# --- seeded negatives -------------------------------------------------------
run_negative() {
  local fixture="$1"
  local code="$2"
  local name="$3"
  local detail="${4:-}"
  local out="${tmp_dir}/${name}.out"
  local err="${tmp_dir}/${name}.err"

  set +e
  nix eval --no-write-lock-file --impure --json --expr '
    let
      f = builtins.getFlake "path:'"${repo_root}"'";
    in
    f.lib.compile "'"${system}"'" (import "'"${fixture}"'")
  ' >"${out}" 2>"${err}"
  local rc=$?
  set -e

  ((rc != 0)) || fail "${name}: the foreign input compiled instead of failing closed"
  grep -Fq "${code}" "${err}" || fail "${name}: the rejection did not carry ${code}
$(cat "${err}")"
  if [[ -n "${detail}" ]]; then
    grep -Fq "${detail}" "${err}" || fail "${name}: the rejection did not name ${detail}
$(cat "${err}")"
  fi
  [[ ! -s "${out}" ]] || fail "${name}: the rejected input still produced a model artifact
$(cat "${out}")"
}

run_negative "${case_dir}/bare-wan-lan-intent.nix" E_TOPO_MISSING_POLICY bare-wan-lan
run_negative "${case_dir}/foreign-class-intent.nix" E_INTENT_SOURCE_BOUNDARY_SIDE_CHANNEL foreign-class upstreamEmulation

# Recovery: the foreign-class fixture is the positive fixture plus one field, so
# removing the field must compile. This proves the negative failed on the class
# and not on an unrelated error in the fixture.
recovered="${tmp_dir}/recovered.nix"
cat >"${recovered}" <<NIX
let
  foreign = import "${case_dir}/foreign-class-intent.nix";
in
{
  esp0xdeadbeef."site-a" = builtins.removeAttrs foreign.esp0xdeadbeef."site-a" [ "upstreamEmulation" ];
}
NIX
if ! compile_report "${recovered}" >/dev/null 2>"${tmp_dir}/recovery.err"; then
  fail "removing the seeded field did not recover the compile:
$(cat "${tmp_dir}/recovery.err")"
fi

echo "PASS compiler-boundary"
