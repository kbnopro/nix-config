{ lib, config, ... }: {
  options.nixos.modules = {
    nvidia-headless = lib.mkOption {
      type = lib.types.deferredModule;
      readOnly = true;
      default = {
        key = "nvidia-headless";
        home-manager.sharedModules = [
          ({ pkgs, ... }: {
            programs.btop.package = pkgs.btop-cuda;
          })
        ];
      };
    };

    nvidia-video-driver = lib.mkOption {
      type = lib.types.deferredModule;
      readOnly = true;
      default = {
        key = "nvidia-video-driver";
        services.xserver.videoDrivers = [ "nvidia" ];
      };
    };
  };
  config = {
    nixos.modules.base = {
      hardware.nvidia.open = lib.mkDefault true;
    };

    nixos.modules.nvidia-video-driver.imports = [
      config.nixos.modules.nvidia-headless
    ];

    perSystem = {
      nixpkgs.config.allowUnfreePackages = [
        "nvidia-kernel-modules"
        "nvidia-settings"
        "nvidia-x11"
      ];
    };
  };
}
