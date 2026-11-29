{
  lib,
  inputs,
  config,
  ...
}:
{
  options = {
    nvf.modules = {
      base = lib.mkOption {
        type = lib.types.deferredModule;
        apply = module: {
          key = "base";
          imports = [ module ];
        };
        default = { };
      };

      full = lib.mkOption {
        type = lib.types.deferredModuleWith {
          staticModules = [ config.nvf.modules.base ];
        };
        apply = module: {
          key = "full";
          imports = [ module ];
        };
        default = { };
      };
    };
  };

  config = {
    homeManager.modules.base =
      homeArgs@{ pkgs, ... }:
      {
        options.nvf = lib.mkOption {
          type = lib.types.deferredModule;
          apply = module: {
            key = "nvf";
            imports = [ module ];
          };
          default = { };
        };

        config =
          let
            colors = homeArgs.config.colors;

            nvf = inputs.nvf.lib.neovimConfiguration {
              inherit pkgs;
              modules = [
                homeArgs.config.nvf
              ];
              extraSpecialArgs = {
                inherit colors inputs;
              };
            };

          in
          lib.mkIf (homeArgs.config.nvf != { }) {
            home = {
              packages = [
                nvf.neovim
              ];
              sessionVariables.EDITOR = lib.getExe' nvf.neovim "nvim";
            };
          };
      };

    users.khanhbui = {
      home.base.nvf.imports = [ config.nvf.modules.base ];
      home.gui.nvf.imports = [ config.nvf.modules.full ];
    };
  };
}
