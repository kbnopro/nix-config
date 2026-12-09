{
  config,
  inputs,
  ...
}:
{
  flake-file.inputs.deploy-rs = {
    url = "github:serokell/deploy-rs";
  };

  perSystem = { pkgs, system, ... }: {
    apps = {
      deploy-rs = inputs.deploy-rs.apps.${system}.default;
    };
  };

  flake.checks = builtins.mapAttrs (
    system: deployLib: deployLib.deployChecks config.flake.deploy
  ) inputs.deploy-rs.lib;
}
