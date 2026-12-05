{
  esp0xdeadbeef."site-a" = {
    pools = {
      p2p.ipv4 = "10.10.0.0/24";
      loopback.ipv4 = "10.19.0.0/24";
    };

    ownership.prefixes = [
      {
        kind = "tenant";
        name = "mgmt";
        ipv4 = "10.20.10.0/24";
      }
    ];

    communicationContract = {
      trafficTypes = [ ];
      services = [
        { name = "admin-web"; }
      ];
      relations = [
        {
          id = "allow-mgmt-to-uplink0";
          priority = 100;
          from = { kind = "tenant"; name = "mgmt"; };
          to = { kind = "external"; scope = "uplink0"; };
          trafficType = "any";
          action = "allow";
        }
        {
          id = "allow-mgmt-to-admin-web";
          priority = 100;
          from = { kind = "tenant"; name = "mgmt"; };
          to = { kind = "service"; name = "admin-web"; };
          trafficType = "any";
          action = "allow";
        }
      ];
    };

    topology = {
      nodes = {
        s-router-core = {
          role = "core";
          uplinks.uplink0 = { ipv4 = [ "0.0.0.0/0" ]; };
        };
        s-router-upstream-selector = { role = "upstream-selector"; };
        s-router-policy = { role = "policy"; };
        s-router-downstream-selector = { role = "downstream-selector"; };
        s-router-access = {
          role = "access";
          attachments = [ { kind = "tenant"; name = "mgmt"; } ];
        };
      };
      links = [
        [ "s-router-core" "s-router-upstream-selector" ]
        [ "s-router-upstream-selector" "s-router-policy" ]
        [ "s-router-policy" "s-router-downstream-selector" ]
        [ "s-router-downstream-selector" "s-router-access" ]
      ];
    };
  };
}
