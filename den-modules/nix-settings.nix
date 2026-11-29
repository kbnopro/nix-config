{
  lib,
  config,
  ...
}:
{
  options.nix.settings = {
    experimental-features = lib.mkOption {
      type = lib.types.listOf lib.types.singleLineStr;
      default = [ ];
    };
  };
  config = {
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];
    };

    nixos.modules.base = {
      nix = {
        inherit (config.nix) settings;
      };
    };
  };
}
