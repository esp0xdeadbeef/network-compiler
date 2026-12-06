{ lib }:

siteKey: declared: nodes: coreUplinks:

let
  recursiveRaw =
    if builtins.isAttrs (declared.recursiveDnsIntent or null) then declared.recursiveDnsIntent else { };
  localRaw =
    if builtins.isList (declared.localDnsSharingIntents or null) then
      declared.localDnsSharingIntents
    else if builtins.isList (declared.localDnsSharingIntent or null) then
      declared.localDnsSharingIntent
    else if builtins.isAttrs (declared.localDnsSharingIntent or null) then
      [ declared.localDnsSharingIntent ]
    else
      [ ];
  hasPluralLocalSharing = builtins.isList (declared.localDnsSharingIntents or null);
  nodeNames = lib.sort builtins.lessThan (builtins.attrNames nodes);
  coreNames = lib.filter (name: (nodes.${name}.role or null) == "core") nodeNames;

  helpers = import ./warnings.nix {
    inherit lib siteKey declared;
  };
  services = import ./services.nix {
    inherit
      lib
      recursiveRaw
      coreNames
      helpers
      ;
  };
  bindings = import ./bindings.nix {
    inherit
      lib
      recursiveRaw
      coreNames
      coreUplinks
      helpers
      services
      ;
  };
  localSharingModule = import ./local-sharing.nix {
    inherit lib localRaw helpers;
  };

  allWarnings = helpers.sortRecords (
    services.warnings ++ bindings.warnings ++ localSharingModule.warnings
  );
  fatalWarnings = lib.filter (entry: entry.code != "DNS_CORE_UPSTREAM_HARDCODED") allWarnings;
  recursiveRelations =
    if fatalWarnings == [ ] && builtins.isList (recursiveRaw.relations or null) then
      helpers.sortRecords recursiveRaw.relations
    else
      [ ];
  communicationServices =
    if fatalWarnings != [ ] then
      [ ]
    else
      map (
        service:
        {
          inherit (service)
            name
            trafficType
            providerNode
            addressAuthority
            recursionMode
            ;
          providers = [ service.providerNode ];
          providerRole = "core";
        }
        # THE RESOLVER'S UPSTREAM MUST SURVIVE THIS PROJECTION.
        #
        # `services.normalized` keeps `forwarders`/`upstreamResolvers` (services.nix copies them
        # explicitly), but this projection rebuilt each record from a fixed field list and dropped
        # both. Everything downstream then saw a resolver with no upstream:
        #
        #   dns.recursive.services[0]            = { name = "core-dns"; forwarders = [ "192.168.1.1" ]; … }
        #   communicationContract.services[0]    = { name = "core-dns"; … }        <- no forwarders
        #
        # and the HAT rendered a core unbound.conf with no forward zone at all, so every name was
        # SERVFAIL on a site whose only working resolver is that address. Measured on the rendered
        # bundle for s-router-clab at cpm 415a126/3fc67b7.
        // lib.optionalAttrs (builtins.isList (service.forwarders or null)) {
          inherit (service) forwarders;
        }
        // lib.optionalAttrs (builtins.isList (service.upstreamResolvers or null)) {
          inherit (service) upstreamResolvers;
        }
      ) services.normalized;
  localSharingRelations = localSharingModule.normalized;
  legacyLocalSharing =
    if hasPluralLocalSharing then
      null
    else if localRaw == [ ] || localSharingRelations == [ ] then
      null
    else
      builtins.head localSharingRelations;
in
{
  schemaVersion = 1;
  # Whether the intent DECLARED recursive DNS, as opposed to whether the
  # normalized dns output is non-empty. The source audit needs the former: a
  # site without recursiveDnsIntent still has a dns record (schemaVersion,
  # warnings, empty collections), but it has no DNS behaviour object to cite.
  recursiveIntentDeclared = builtins.hasAttr "recursiveDnsIntent" declared;
  recursive = {
    services = services.normalized;
    relations = recursiveRelations;
    bindings = bindings.normalized;
  };
  localSharing = legacyLocalSharing;
  inherit localSharingRelations;
  warnings = allWarnings;
  communicationContract = {
    services = communicationServices;
    relations = recursiveRelations;
  };
}
