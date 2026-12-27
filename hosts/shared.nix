{ ... }: {
  imports = [
    ../user/apps/terminal/hc.nix
    ../system/apps/starship.nix
  ];

  home.sessionVariables = {
    EDITOR = "nvim";
  };

  # Disable manuals until sourcehut references are removed from home-manager
  manual.manpages.enable = false;
  manual.json.enable = false;
  manual.html.enable = false;
}

