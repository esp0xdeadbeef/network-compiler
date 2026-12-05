# FS-173-HDS-010-SDS-010-SMS-010 seeded negative: the minimal valid intent plus
# one downstream-class field. The compiler must reject it before any output.
let
  minimal = import ./minimal-intent.nix;
in
{
  esp0xdeadbeef."site-a" = minimal.esp0xdeadbeef."site-a" // {
    upstreamEmulation = {
      technology = "pppoe";
    };
  };
}
