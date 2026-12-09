{ inputs, ... }:
{
  imports = [
    inputs.flake-file.flakeModules.default
    inputs.flake-file.flakeModules.auto-follow
  ];
  flake-file = {
    description = "kb's systems";

    do-not-edit = ''
      # The source of truth for its content is merged from across any number of files.
      # Each input is declared in the module where it belongs.
      # https://flake-file.denful.dev/
    '';

    inputs = {
      flake-parts.url = "github:hercules-ci/flake-parts";
      import-tree.url = "github:vic/import-tree";
      flake-file.url = "github:denful/flake-file";
    };
  };
}
