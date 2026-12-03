{
  perSystem = {
    nixpkgs.config.allowUnfreePackages = [
      "discord"
      "discord-unwrapped"
    ];
  };

  users.khanhbui.home.gui = {
    programs.discord = {
      enable = true;
      # Default to true, but we explicitly set it
      settings.SKIP_HOST_UPDATE = true;
    };
  };
}
