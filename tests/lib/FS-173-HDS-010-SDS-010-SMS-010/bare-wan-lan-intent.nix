# FS-173-HDS-010-SDS-010-SMS-010 seeded negative: a bare WAN<->LAN intent.
# It has a core, an access node, one uplink and one link, and no policy stage,
# so it is not a valid minimal compiler input.
{
  esp0xdeadbeef."site-a" = {
    topology = {
      nodes = {
        s-router-core = {
          role = "core";
          uplinks.uplink0 = {
            ipv4 = [ "0.0.0.0/0" ];
          };
        };
        s-router-access = {
          role = "access";
        };
      };
      links = [
        [
          "s-router-core"
          "s-router-access"
        ]
      ];
    };
  };
}
