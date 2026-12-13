{ lib, ... }: {
  options.nixos = {
    modules.immich = lib.mkOption {
      type = lib.types.deferredModule;
      apply = module: {
        key = "immich";
        imports = [ module ];
      };
    };
  };

  config = {
    nixos.modules.immich =
      _nixosArgs@{ config, ... }:
      let
        immichPortString = toString config.services.immich.port;
        immichHost = config.services.immich.host;
      in
      {
        services.immich = {
          enable = true;
        };
        services.tailscale.serve = {
          enable = true;
          services = {
            immich = {
              endpoints = {
                "tcp:${immichPortString}" = "http://${immichHost}:${immichPortString}";
              };
            };
          };
        };
      };
  };
}
