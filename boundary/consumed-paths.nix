# THE COMPILER'S CONSUMED-PATH DECLARATION.
#
# FS-172-HDS-020-SDS-010-SMS-010: "every canonical JSON pointer a repository
# reads is declared, and every declared pointer is actually read". This is the
# compiler's declaration: the source classes and exact keys it is allowed to read.
#
# The audit (`tests/FS-172-HDS-020-SDS-010-SMS-010-boundary-manifest.sh`) runs both
# directions: a read not listed here is BOUNDARY_PATH_UNDECLARED, and an entry no
# code reads is BOUNDARY_PATH_DEAD.
#
# Entries are EXACT dotted paths. A wildcard, a prefix, or a bare section name
# (`topology`, `nodes`) is not a declaration and is rejected by the audit.
#
# Each entry cites the FS row that grants it. A path that no FS row grants may not
# be declared at all: adding it to silence the audit is a lie about what this layer
# consumes (FS-172-HDS-020-SDS-010-SMS-010, "STOP — READ THIS BEFORE YOU DO
# ANYTHING ELSE").
[
  # FS-030 Intent Authority Boundary: intent owns topology (nodes and their ports),
  # offers/selects, permission, DNS policy, overlays, exposure, NAT mode, prefixes.
  {
    pointer = "topology.nodes";
    fs = "FS-030";
    why = "the site's modeled nodes; the compiler's only source of scope existence";
  }
  {
    pointer = "topology.links";
    fs = "FS-030";
    why = "the modeled links between nodes; wiring is intent-owned topology, not realization";
  }
  {
    pointer = "topology.structure";
    fs = "FS-030";
    why = "the modeled structure a site declares (nodes, links and their roles)";
  }
  {
    pointer = "topology.nodes.ports";
    fs = "FS-030";
    why = "the modeled ports of a node (per-node structure, not identity)";
  }
  # FS-040 Public Inventory Boundary: realization facts the inventory owns.
  {
    pointer = "realization.nodes";
    fs = "FS-040";
    why = "hosts, interfaces, bridges, VLANs, addresses, adapters — realization facts";
  }
]
