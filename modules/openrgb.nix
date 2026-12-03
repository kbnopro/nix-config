{ lib, ... }: {
  options.nixos = {
    modules.openrgb = lib.mkOption {
      type = lib.types.deferredModule;
      apply = module: {
        key = "openrgb";
        imports = [ module ];
      };
    };
  };
  config = {
    nixos.modules.openrgb =
      _nixosArgs@{ pkgs, config, ... }:
      let
        cfg = config.services.hardware.openrgb;
        hasNvidia = builtins.elem "nvidia" config.services.xserver.videoDrivers;
        nvidiaPkg = if hasNvidia then config.hardware.nvidia.package else "";
      in
      {
        services.hardware.openrgb = {
          enable = true;
          package = pkgs.openrgb-with-all-plugins;
        };
        systemd.services.openrgb = {
          path = [
            nvidiaPkg
          ];
          environment = {
            QT_QPA_PLATFORM = "offscreen";
          };
          serviceConfig.ExecStart = lib.mkForce (
            lib.escapeShellArgs ([
              (lib.getExe cfg.package)
              # TODO: figure out a way to load plugins
              "--startminimized"
              "--server"
              "--profile"
              "profile"
            ])
          );
        };
      };
  };
}
