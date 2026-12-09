{ inputs, ... }: {
  flake-file.inputs.spicetify-nix.url = "github:Gerg-L/spicetify-nix";

  perSystem = {
    nixpkgs.config.allowUnfreePackages = [
      "spotify"
    ];
  };

  users.khanhbui.home.gui =
    _hmArgs@{ pkgs, config, ... }:
    let
      # Original starry night
      spicePkgs = inputs.spicetify-nix.legacyPackages.${pkgs.stdenv.system};

      colors = config.colors;

      spiceOverrideColor = pkgs.writeTextFile {
        name = "color.ini";
        destination = "/color.ini";
        text = with colors; ''
          [Base]
          star                    = FFFFFF
          star-glow               = FFFFFF
          shooting-star           = FFFFFF
          shooting-star-glow      = FFFFFF

          main                    = 000000 ; becomes 100% transparent via javascript
          main-elevated           = ${surfaceContainerHigh}
          card                    = ${surfaceContainerHigh}

          sidebar                 = ${surfaceContainerLowest} ; bottom part of sky
          sidebar-alt             = ${surfaceContainerHigh} ; top part of sky

          text                    = ${onSurface}
          subtext                 = ${onSurfaceVariant}

          button-active           = ${primary}
          button                  = ${primary}
          button-disabled         = 000000

          highlight               = 191919
          highlight-elevated      = 152238 

          shadow                  = ${shadow}
          selected-row            = FFFFFF
          misc                    = 7F7F7F
          notification-error      = E22134 
          notification            = 4687d6
          tab-active              = 333333
          player                  = 181818
        '';
      };

      spiceCustomTheme = pkgs.runCommand "theme" { } ''
        mkdir $out
        cp -r ${spicePkgs.themes.starryNight.src}/* $out/
        rm $out/color.ini
        rm $out/theme.js
        cp ${./spicetify-theme.js} $out/theme.js
        cp -r ${spiceOverrideColor}/* $out/
      '';
    in
    {
      imports = [
        inputs.spicetify-nix.homeManagerModules.spicetify
      ];

      wayland.windowManager.hyprland.settings.window_rule = [
        {
          match = {
            class = "Spotify";
          };
          opacity = toString colors.opacity;
        }
      ];

      programs.spicetify = {
        enable = true;
        theme = spicePkgs.themes.starryNight // {
          name = "stylix";
          src = spiceCustomTheme;
        };
        colorScheme = "Base";
      };
    };
}
