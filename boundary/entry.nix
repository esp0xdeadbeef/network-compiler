# THE COMPILER'S PUBLIC ENTRY, AS A DECLARATION.
#
# FS-172-HDS-020-SDS-010-SMS-010 §Module Failure Conditions: "The audit cannot
# determine a repository's read set and reports success anyway — an undeterminable
# read set is a failure, never a pass."
#
# A bare `inputs:` function has no introspectable argument set, so nothing can be
# declared about what it consumes. The entry must be an attribute-set pattern.
{
  # The exact argument set the public entry may take. `builtins.functionArgs` on
  # the entry must produce exactly these names, and the pattern may not use `...`.
  args = [ "intent" "inventory" ];
}
