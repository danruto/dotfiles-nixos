{ pkgs, pkgs-unstable, ... }:

let
  stable-packages = with pkgs; [
    # blueman
    vesktop
  ];

  unstable-packages = with pkgs-unstable; [
    # mpv - using flatpak instead
    slack
  ];
in
{
  home.packages = stable-packages ++ unstable-packages;

}
