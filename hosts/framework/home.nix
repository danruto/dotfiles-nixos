{ config, pkgs, pkgs-unstable, osConfig, ... }:
let
  hc = pkgs.callPackage ../../user/apps/terminal/herdr-core.nix { };
in
{

  home.username = "danruto";
  home.homeDirectory = "/home/danruto";

  # programs.home-manager.enable = true;

  imports = [
    ../shared.nix # Shared home configurations
    ../../user/shell/sh.nix # Fish config
    ../../user/shell/tui.nix # Useful cli/tui apps
    ../../user/apps/git/git.nix # My git config
    ../../user/lang/cc/cc.nix # C and C++ tools
    # ../../user/lang/rust/rust.nix # Rust tools
    ../../user/lang/typescript/typescript.nix # typescript tools
    # ../../user/lang/go/go.nix # go tools
    ../../user/lang/lua/lua.nix # lua tools
    ../../user/lang/nix/nix.nix # nix tools
    ../../user/lang/shell/shell.nix # shell tools
    # ../../user/apps/terminal/lazyvim.nix
    ../../user/apps/terminal/myvim.nix
    ../../user/apps/terminal/music.nix
    ../../user/apps/terminal/curl.nix # network request cli/tuis
    ../../user/apps/terminal/helix-fork.nix
    ../../user/apps/terminal/kitty.nix
    ../../user/apps/terminal/foot.nix
    ../../user/apps/terminal/herdr-app.nix # Herdr desktop app layouts/mods
    ../../user/apps/terminal/rex-sync.nix
    ../../user/wm/hyprland/hyprland.nix
    ../../user/wm/niri/niri.nix
    ../../user/apps/ai/llm.nix
    # ../../user/apps/ai/lmstudio.nix
    # ../../user/apps/fileman/thunar.nix
    ../../user/apps/fileman/cosmic.nix
    ../../user/apps/fileman/yazi.nix
    ../../user/apps/fileman/elio.nix
    ../../user/apps/gui/gui.nix
    # ../../user/apps/gui/neovide.nix
    # zed - switched to flatpak (dev.zed.Zed), see configuration.nix
    ../../user/apps/networking/wireguard.nix
    ../../user/apps/networking/ssh.nix
    ../../user/apps/security/1password.nix
    ../../user/apps/security/protonvpn.nix
    ../../system/hardware/monitor.nix
    ../../user/hardware/keyboard.nix
    # ../../user/apps/virt/virt.nix
  ];

  home.packages = with pkgs; [
    # cachix
    diff-so-fancy
    git
    # waydroid-helper
    fakeroot
    # libreoffice-fresh - switched to flatpak
    # gitbutler - switched to flatpak
    (pkgs.symlinkJoin {
      name = "yaak-wrapped";
      paths = [ pkgs-unstable.yaak ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/yaak-app-client \
          --set WEBKIT_DISABLE_DMABUF_RENDERER 0 \
          --prefix XDG_DATA_DIRS : "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}" \
          --prefix XDG_DATA_DIRS : "${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}" \
          --prefix XDG_DATA_DIRS : "${pkgs.gtk4}/share/gsettings-schemas/${pkgs.gtk4.name}" \
          --prefix XDG_DATA_DIRS : "${pkgs.adwaita-icon-theme}/share" \
          --set GIO_MODULE_DIR "${pkgs.glib-networking}/lib/gio/modules/"
      '';
    })
  ];
  home.stateVersion = "26.05";


  # Enable automatic start/restart of systemd user services
  systemd.user.startServices = "sd-switch";

  local.rexSync.rexBin = "${osConfig.services.rex.package}/bin/rex";

  # Blocks logind's IdleAction (system/hardware/power.nix) while any hc agent
  # terminal reports "working". The inhibitor is held continuously, not
  # re-taken per poll: logind only checks at IdleActionSec intervals, so a gap
  # at that instant would suspend.
  systemd.user.services.agent-awake = {
    Unit.Description = "Keep the PC awake while an AI agent is working";
    Service = {
      ExecStart = "${pkgs.writeShellApplication {
        name = "agent-awake";
        runtimeInputs = [ hc pkgs.jq pkgs.procps pkgs.systemd ];
        text = ''
          pid=""
          while :; do
            if pgrep -u "$(id -u)" -f 'herdr-core serve' >/dev/null \
              && hc ls --json 2>/dev/null | jq -e '.terminals | any(.status == "working")' >/dev/null; then
              if [ -z "$pid" ]; then
                systemd-inhibit --what=idle --who=agent-awake --why="AI agent working" sleep infinity &
                pid=$!
              fi
            elif [ -n "$pid" ]; then
              kill "$pid"
              pid=""
            fi
            sleep 60
          done
        '';
      }}/bin/agent-awake";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # gtk theme now comes from stylix.targets.gtk (user/theme.nix); the old
  # hand-written block was removed so the palette is the single source.
  programs.home-manager.enable = true;

  programs.starship.enable = true;
  programs.starship.settings = {
    gcloud.disabled = true;
    kubernetes.disabled = false;
    git_branch.style = "242";
    directory.style = "bold blue dimmed";
    directory.truncate_to_repo = false;
    directory.truncation_length = 8;
    python.disabled = true;
    ruby.disabled = true;
    hostname.ssh_only = false;
    hostname.style = "bold green";
    memory_usage.disabled = false;
    memory_usage.threshold = -1;
  };

  home.file.".config/rofi/config.rasi".source = ../../user/config/rofi.rasi;

  programs.nix-index =
    {
      enable = true;
      enableFishIntegration = true;
    };

  # programs.fish.enable = true;
  # programs.zsh.enable = true;
}

