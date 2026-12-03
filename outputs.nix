{
  nixpkgs,
  flake-parts,
  import-tree,
  ...
}@inputs:
let
  lib = nixpkgs.lib;
in
(flake-parts.lib.mkFlake { inherit inputs; } {
  systems = [
    "x86_64-linux"
    "x86_64-darwin"
    "aarch64-linux"
    "aarch64-darwin"
  ];

  imports = [
    (import-tree.filterNot (lib.hasSuffix ".pkg.nix") ./modules)
  ];
})
