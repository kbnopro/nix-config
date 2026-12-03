{
  users.khanhbui.home.gui =
    _hmArgs@{ pkgs, ... }:
    {
      home.packages = with pkgs; [
        nerd-fonts.space-mono
      ];
    };
}
