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
    flake-file.inputs.nvf = {
      url = "github:notashelf/nvf";
    };

    homeManager.modules.base =
      hmArgs@{ pkgs, ... }:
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
            colors = hmArgs.config.colors;

            nvf = inputs.nvf.lib.neovimConfiguration {
              inherit pkgs;
              modules = [
                hmArgs.config.nvf
              ];
              extraSpecialArgs = {
                inherit colors inputs;
              };
            };

          in
          lib.mkIf (hmArgs.config.nvf != { }) {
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
