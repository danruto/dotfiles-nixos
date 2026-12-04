{ lib, pkgs, pkgs-unstable, username, ... }:

let
  version = "2026.10.4";
  cloudflared = pkgs-unstable.cloudflared.overrideAttrs {
    inherit version;
    src = pkgs-unstable.fetchFromGitHub {
      owner = "cloudflare";
      repo = "cloudflared";
      tag = version;
      hash = "sha256-HuKjytbGutwjUMepozeUmeeHczm4qI7vMvS+hgLsaZ0=";
    };
    vendorHash = "sha256-WtGk5HE6PxAWqwvj8mAAzobuoSw+y6BqBEEB0hRQafk=";
    ldflags = [
      "-s"
      "-w"
      "-X main.Version=${version}"
      "-X github.com/cloudflare/cloudflared/cmd/cloudflared/updater.BuiltForPackageManager=nixpkgs"
    ];
  };
in
{
  home.packages = [ cloudflared ];

  # Serving this host over ssh needs a persistent outbound connection to the
  # Cloudflare edge — nothing dials in, so a daemon must hold it open. With no
  # arguments `tunnel run` reads ~/.cloudflared/config.yml, so the tunnel id,
  # credentials, and ingress stay per-host outside nix. One-time setup per host:
  #   cloudflared tunnel login
  #   cloudflared tunnel create <host>
  #   cloudflared tunnel route dns <host> ssh-<host>.pixelbru.sh
  # then point config.yml's ingress at ssh://localhost:22. Hosts that skip this
  # have no config.yml and the service stays dormant.
  systemd.user.services.cloudflared-tunnel = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit = {
      Description = "cloudflared tunnel";
      ConditionPathExists = "%h/.cloudflared/config.yml";
    };
    Service = {
      ExecStart = "${cloudflared}/bin/cloudflared tunnel run";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Every exe.dev host — the management surface and every VM behind it — answers
  # with one shared certificate, signed by the account CA and issued to the
  # principals `exe.dev` and `*.exe.dev`. Trusting that CA therefore trusts every
  # VM the account will ever create, which is what makes a VM created by tooling
  # reachable at all: neither just nor an agent shell gives ssh a tty to prompt
  # an unknown host on, so without this a fresh VM simply fails.
  #
  # Kept in a file of its own so ~/.ssh/known_hosts stays mutable and stays first
  # in the search order, and ssh still records ordinary hosts where it always did.
  home.file.".ssh/known_hosts_exedev".text = ''
    @cert-authority exe.dev,*.exe.dev ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJHazMa+PYpGwkvKHQfIav6yR69kKrzyqiii/YGdeCs
  '';

  # home-manager owns ~/.ssh/config when programs.ssh.enable = true,
  # so any "global" defaults must live here as a Host * matchBlock.

  # One agent owns SSH: gpg-agent, whose key passphrase is preset at login by
  # system/security/gpg.nix. Any other value — gnome-keyring's stale
  # /run/user/1000/gcr/ssh, or a pane that inherited one — leaves ssh with no
  # agent, so it blocks on a passphrase prompt nothing can answer and git pull
  # hangs instead of failing fast.
  home.sessionVariables = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
    SSH_AUTH_SOCK = "\${XDG_RUNTIME_DIR}/gnupg/S.gpg-agent.ssh";
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # cloudflared tunnel route dns <name> <ssh-name>.pixelbru.sh
    settings = {
      "*.pixelbru.sh" = {
        ProxyCommand = "${cloudflared}/bin/cloudflared access ssh --hostname %h";
        User = username;
        IdentitiesOnly = "yes";
      };

      "ssh-nm.pixelbru.sh" = {
        IdentityFile = "~/.ssh/ssh-nm_ed25519";
        ServerAliveInterval = 30;
        ServerAliveCountMax = 4;
      };

      # VMs are reached at <name>.exe.xyz, which the shared certificate does not
      # list as a principal — the name it is issued to is exe.dev, the front door
      # every one of these connections actually goes through. HostKeyAlias
      # verifies them under that name. No per-VM identity is given up, because
      # there is none to give up: the VMs do not have host keys of their own.
      "*.exe.xyz" = {
        # Every VM logs in as exedev; without this a bare `ssh <vm>.exe.xyz`
        # offers the local username and is refused after the host key verifies.
        User = "exedev";
        HostKeyAlias = "exe.dev";
      };

      "*" = {
        IdentityFile = "~/.ssh/dsok-pb";
        UserKnownHostsFile = "~/.ssh/known_hosts ~/.ssh/known_hosts_exedev";
      };
    };
  };
}
