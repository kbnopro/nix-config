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
    trusted-users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
    };
  };
  config = {
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];
      trusted-users = [ "khanhbui" ];
    };

    nixos.modules.base = {
      nix = {
        inherit (config.nix) settings;
      };
    };
  };
}
