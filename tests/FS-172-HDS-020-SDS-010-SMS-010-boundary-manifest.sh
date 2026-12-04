#!/usr/bin/env bash
# GAMP-ID: FS-172-HDS-020-SDS-010-SMS-010
# GAMP-SCOPE: software-module-test (consumed-path declaration and audit)
#
# FS-172-HDS-020-SDS-010 §"Boundary Predicate Map": `BND-PATH-DECL-BASE` — "every
# canonical path read is declared; every declared path is read (no dead grants)".
# FS-172 "Derived-Fact Source Necessity": a layer imports its input; it does not
# reconstruct it.
#
# The predicate is implemented once, in `tests/lib/boundary-manifest.sh`
# (byte-identical in every network-* repository); this file points it at this
# repository's own `boundary/consumed-paths.nix`. It implements BND-PATH-DECL-BASE
# and nothing else: entry arguments, identity derivation, registry versioning and
# raw-model reads are other predicates (BND-NO-RECONSTRUCT, BND-NO-RAW-INPUT,
# FS-172-HDS-010-SDS-010-SMS-010) and have their own rows.
set -euo pipefail
repo_root="${SMS_TEST_REPO_ROOT:-$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)}"
exec bash "${repo_root}/tests/lib/boundary-manifest.sh" "${repo_root}"
