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
  imports = [
    (import-tree.filterNot (lib.hasSuffix ".pkg.nix") ./modules)
  ];
})
