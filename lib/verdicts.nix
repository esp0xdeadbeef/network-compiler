let
  permissive = [ "allow" "accept" ];
  verdict = action: if builtins.isString action && builtins.elem action permissive then "accept" else "drop";
  permits = action: verdict action == "accept";
in
{
  inherit permissive verdict permits;
  relationPermits = relation: permits (if builtins.isAttrs relation then relation.action or null else null);
}
