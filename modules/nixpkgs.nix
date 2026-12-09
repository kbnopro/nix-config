{
  inputs,
  lib,
  withSystem,
  ...
}:
{
  # Pinned to the first master commit shipping llama.cpp 1.1.1, which adds
  # Qwen4 support. nixos-unstable still has 1.1.0. Revert to
  # "nixpkgs/nixos-unstable" once it catches up (>= 4e8fb7ec).
  flake-file.inputs.nixpkgs.url = "github:NixOS/nixpkgs/4e8fb7ec6c3a95ccc65b25cf193af99e23d96366";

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
