# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ lib, pkgs, username, hostname, timezone, locale, nixos-hardware, ... }:

with lib;
{
  imports =
    [
      # lanzaboote.nixosModules.lanzaboote,
      # nixos-hardware.nixosModules.common-hidpi,
      nixos-hardware.nixosModules.framework-12th-gen-intel
      nixos-hardware.nixosModules.common-pc-ssd
      # nixos-hardware.nixosModules.common-cpu-intel
      # nixos-hardware.nixosModules.common-gpu-intel
      ./hardware-configuration.nix
      ../../system/hardware/bluetooth.nix
      # ../../system/hardware/monitor.nix
      ../../system/hardware/opengl.nix
      ../../system/hardware/power.nix
      ../../system/hardware/thunderbolt-reconnect.nix
      ../../system/security/gpg.nix
      ../../system/security/blocklist.nix
      ../../system/security/sshd.nix
      ../../system/wm/fonts.nix
      ../../system/apps/starship.nix
      # ../../system/apps/steam.nix
      # ../../system/apps/lutris.nix

      ../../system/wm/wayland.nix
      ../../system/wm/hyprland.nix
      ../../system/wm/niri.nix
      ../../system/wm/dms.nix

      ../../system/apps/docker.nix
      ../../system/apps/rex.nix

      ../../user/apps/fileman/nautilus.nix
      ../../user/apps/browser/helium.nix
    ];


  # Setup bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelParams = [ "mem_sleep_default=deep" ];
  # boot.extraModulePackages = with pkgs.linuxPackages_latest; [
  #   v4l2loopback
  # ];
  # boot.extraModprobeConfig = ''
  #   options v4l2loopback devices=1 video_nr=1 card_label="OBS Cam" exclusive_caps=1
  # '';
  boot.kernel.sysctl."vm.swappiness" = 10;


  security.polkit.enable = true;

  nix.settings.download-buffer-size = 524288000;
  # The default runs 20 builds with 20 threads each, which starves timing-sensitive
  # tests and slows every build. Four builds of eight threads suits 20 cores.
  nix.settings.max-jobs = 4;
  nix.settings.cores = 8;

  # Community binary caches (nix-community, hyprland) are now shared across all
  # NixOS hosts via system/nix/binary-caches.nix (wired in lib/mkSystem.nix).
  # niri's cache is added by niri.nixosModules.binary-cache; cache.nixos.org is
  # a default.

  # Fix nix path
  nix.nixPath = [
    "nixpkgs=/nix/var/nix/profiles/per-user/root/channels/nixos"
    "nixos-config=$HOME/dotfiles/system/configuration.nix"
    "/nix/var/nix/profiles/per-user/root/channels"
  ];

  # Experimental features
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # Ensure nix flakes are enabled
  nix.package = pkgs.nixVersions.stable;
  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  nixpkgs.config.allowUnfree = true;

  # TODO: Move to modules Networking
  networking.hostName = hostname; # Define your hostname.
  networking.networkmanager.enable = true;

  # One-off login: `sudo tailscale up --hostname=framework`.
  services.tailscale.enable = true;

  # Timezone and locale
  time.timeZone = timezone; # time zone
  i18n.defaultLocale = locale;

  # User account
  users.users.${username} = {
    isNormalUser = true;
    description = username;
    extraGroups = [ "networkmanager" "wheel" "docker" "libvirtd" ];
    packages = with pkgs; [ ];
    uid = 1000;
  };
  security.sudo.wheelNeedsPassword = false;

  security.pam.loginLimits = [
    { domain = "*"; type = "-"; item = "nofile"; value = "1048576"; }
  ];
  systemd.settings.Manager.DefaultLimitNOFILE = "1048576:1048576";
  systemd.user.extraConfig = "DefaultLimitNOFILE=1048576:1048576";

  # virt
  virtualisation.libvirtd.enable = false;
  virtualisation.waydroid.enable = false;
  programs.virt-manager.enable = false;

  services.fprintd.enable = true;
  # security.pam.services.login.fprintAuth = true;

  programs.nix-ld.enable = true;
  # GPUI/Zed-based binaries (e.g. waku) need these at runtime
  programs.nix-ld.libraries = with pkgs; [
    libxcb
    libxkbcommon
    wayland
    vulkan-loader
    libx11
  ];

  # Prebuilt bundles ship an FHS-built libxkbcommon that looks in /usr/share/X11/xkb
  environment.sessionVariables.XKB_CONFIG_ROOT = "/run/current-system/sw/share/X11/xkb";

  # System packages
  environment.systemPackages = with pkgs; [
    vim
    xkeyboard-config
    wget
    fish
    git
    home-manager
    starship
    framework-tool
    fw-ectool
  ];

  environment.shells = with pkgs; [ fish ];
  users.defaultUserShell = pkgs.fish;
  programs.fish.enable = true;

  # programs.obs-studio = {
  #   enable = true;
  #   enableVirtualCamera = true;
  # };

  services.flatpak.enable = true;
  services.flatpak.packages = [
    "com.gitbutler.gitbutler"
    "com.obsproject.Studio"
    "dev.zed.Zed"
    "io.mpv.Mpv"
    "org.libreoffice.LibreOffice"
  ];

  # Zed's flatpak escapes the sandbox at startup and runs the editor on the
  # host, which fails on NixOS (no FHS libwayland/libasound) -> the window
  # never appears. Keep it inside the Freedesktop runtime instead.
  services.flatpak.overrides."dev.zed.Zed".Environment.ZED_FLATPAK_NO_ESCAPE = "1";

  services.fwupd.enable = true;
  services.fwupd.extraRemotes = [ "lvfs-testing" ];
  services.fwupd.uefiCapsuleSettings.DisableCapsuleUpdateOnDisk = true;

  # Enable bolt daemon for Thunderbolt device authorization
  services.hardware.bolt.enable = true;


  # Systemd service to handle Thunderbolt dock USB initialization
  systemd.services.thunderbolt-usb-rescan = {
    description = "Rescan USB devices on Thunderbolt connection";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash -c 'echo 1 | tee /sys/bus/pci/rescan; sleep 1; for usb in /sys/bus/usb/devices/*/authorized; do echo 1 > $usb 2>/dev/null || true; done'";
    };
  };

  services.udev.extraRules = ''
    # Keyboard rule
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{serial}=="*vial:f64c2b3c*", MODE="0660", GROUP="users", TAG+="uaccess", TAG+="udev-acl"

    # Thunderbolt: Auto-authorize new devices
    ACTION=="add", SUBSYSTEM=="thunderbolt", ATTR{authorized}=="0", ATTR{authorized}="1"

    # Trigger USB rescan service when Thunderbolt device connects
    ACTION=="add", SUBSYSTEM=="thunderbolt", TAG+="systemd", ENV{SYSTEMD_WANTS}="thunderbolt-usb-rescan.service"

    # Disable autosuspend for the dock's VIA Labs hubs only. Matching every
    # class-09 hub also caught the xHCI root hubs and blocked deep C-states.
    ACTION=="add", SUBSYSTEM=="usb", ATTR{bDeviceClass}=="09", ATTR{idVendor}=="2bd5", ATTR{power/control}="on", ATTR{power/autosuspend}="-1"
  '';

  # It is ok to leave this unchanged for compatibility purposes
  system.stateVersion = "23.11";

}
