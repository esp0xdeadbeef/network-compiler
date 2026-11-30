#!/usr/bin/env bash
# GAMP-ID: RTM-GUARD-COMP-FS-030-HDS-010-SDS-030-SMS-010-OVERLAY-CANONICAL-ACCESS-ATTACHMENT-CANONICAL-STAGE-LINK-MATRIX-001
set -euo pipefail

ROOT="${NETWORK_COMPILER_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}"

# `<nixpkgs>` resolves through NIX_PATH, and NIX_PATH is not the same here as on a
# workstation: CI sets it to the empty string, which is not "unset" -- the default
# `nixpkgs=flake:nixpkgs` entry is only installed when the variable is absent. So
# this case evaluated a DIFFERENT nixpkgs in CI and asserted on a different `lib`:
#
#   error: canonical stage link matrix mismatch:
#     [{"actual":false,"expected":true,"ok":false,"pair":"access->downstream-selector"}]
#
# It was green locally and red in CI for that reason alone. The pin is taken from
# this repository's own committed flake.lock, the idiom the rest of the fleet
# already uses, so the ambient NIX_PATH stops being an input to the result.
source "${ROOT}/tests/lib/pinned-nixpkgs.sh"
pin_nixpkgs "${ROOT}"

# `import <nixpkgs>`, now pointed at the committed pin by the line above.
nix eval --impure --expr '
let
  pkgs = import <nixpkgs> { };
  lib = pkgs.lib;
  stageLinks = import '"$ROOT"'/lib/correctness/topology/stage-links.nix { inherit lib; };

  roles = [
    "access"
    "downstream-selector"
    "policy"
    "upstream-selector"
    "core"
  ];

  stageIndex = {
    access = 0;
    downstream-selector = 1;
    policy = 2;
    upstream-selector = 3;
    core = 4;
  };

  abs = n: if n < 0 then -n else n;

  evalPair =
    leftRole: rightRole:
    let
      nodes = {
        left.role = leftRole;
        right.role = rightRole;
      };
      result = builtins.tryEval (
        stageLinks.validateCanonicalStageLinks "matrix-site" nodes [ ] [
          [ "left" "right" ]
        ]
      );
      expected = abs (stageIndex.${leftRole} - stageIndex.${rightRole}) == 1;
    in
    {
      pair = "${leftRole}->${rightRole}";
      inherit expected;
      actual = result.success && result.value;
      ok = expected == (result.success && result.value);
    };

  pairResults =
    builtins.concatMap
      (leftRole: map (rightRole: evalPair leftRole rightRole) roles)
      roles;

  failures = builtins.filter (row: !row.ok) pairResults;

  baseNodes = {
    access.role = "access";
    downstream.role = "downstream-selector";
    policy.role = "policy";
    upstream.role = "upstream-selector";
    core.role = "core";
  };

  baseResult = builtins.tryEval (
    stageLinks.validateCanonicalStageLinks "base-site" baseNodes [ ] [
      [ "access" "downstream" ]
      [ "downstream" "policy" ]
      [ "policy" "upstream" ]
      [ "upstream" "core" ]
    ]
  );

  reverseBaseResult = builtins.tryEval (
    stageLinks.validateCanonicalStageLinks "base-site" baseNodes [ ] [
      [ "downstream" "access" ]
      [ "policy" "downstream" ]
      [ "upstream" "policy" ]
      [ "core" "upstream" ]
    ]
  );

  sharedAttachmentResult = builtins.tryEval (
    stageLinks.validateCanonicalStageLinks "shared-core-access-site" {
      access = {
        role = "access";
        attachments = [
          {
            kind = "tenant";
            name = "provider-handoff-a";
          }
        ];
      };
      core = {
        role = "core";
        attachments = [
          {
            kind = "tenant";
            name = "provider-handoff-a";
          }
        ];
      };
    } [ ] [
      [ "access" "core" ]
    ]
  );

  mismatchedAttachmentResult = builtins.tryEval (
    stageLinks.validateCanonicalStageLinks "shared-core-access-site" {
      access = {
        role = "access";
        attachments = [
          {
            kind = "tenant";
            name = "provider-handoff-a";
          }
        ];
      };
      core = {
        role = "core";
        attachments = [
          {
            kind = "tenant";
            name = "provider-handoff-b";
          }
        ];
      };
    } [ ] [
      [ "access" "core" ]
    ]
  );

  total = builtins.length pairResults;
  valid = builtins.length (builtins.filter (row: row.expected) pairResults);
  invalid = total - valid;
in
if failures != [ ] then
  builtins.throw ("canonical stage link matrix mismatch: " + builtins.toJSON failures)
else if !(baseResult.success && baseResult.value) then
  builtins.throw "canonical base scheme failed"
else if !(reverseBaseResult.success && reverseBaseResult.value) then
  builtins.throw "canonical base scheme failed when links were listed in reverse endpoint order"
else if sharedAttachmentResult.success then
  builtins.throw "shared core/access attachment should be rejected; FS-030-HDS-010-SDS-050-SMS-010 forbids direct core-to-access links"
else if mismatchedAttachmentResult.success then
  builtins.throw "mismatched core/access attachment should not be accepted"
else
  {
    inherit total valid invalid;
    base = true;
    reverseBase = true;
    sharedAttachmentRejected = true;
    mismatchedAttachmentRejected = true;
  }
' >/dev/null

echo "PASS canonical-stage-link-matrix"
