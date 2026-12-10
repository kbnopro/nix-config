{
  inputs,
  lib,
  withSystem,
  ...
}:
{
  flake-file.inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  perSystem =
    {
      system,
      pkgs,
      ...
    }:
    {
      imports = [ "${inputs.nixpkgs}/nixos/modules/misc/nixpkgs.nix" ];
      nixpkgs.hostPlatform = { inherit system; };
      legacyPackages = pkgs;
    };

  nixos.modules.base =
    _nixosArgs@{ pkgs, config, ... }:
    {
      # TODO: This hardcode system can be solved by facters, so ig todo facter
      nixpkgs.pkgs = withSystem "x86_64-linux" (lib.getAttr "pkgs");
      home-manager.useGlobalPkgs = true;
    };
}
