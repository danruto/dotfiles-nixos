{ pkgs, ... }:

let
  # Apple container machines take a new DHCP address on every boot and get no
  # DNS name (their NIC has no multicast, so mDNS is out too). Look the address
  # up by machine name at connect time instead.
  machineIp = pkgs.writeShellApplication {
    name = "container-machine-ip";
    text = ''
      if [ $# -ne 1 ]; then
        echo "usage: container-machine-ip <machine>" >&2
        exit 2
      fi
      /usr/local/bin/container machine inspect "$1" | /usr/bin/plutil -extract 0.ipAddress raw -o - -
    '';
  };
in
{
  home.packages = [ machineIp ];

  # `ssh dev-arch` reaches the machine wherever it booted. HostKeyAlias keeps
  # its host key filed under the name rather than the address of the day.
  programs.ssh.settings."dev-arch" = {
    ProxyCommand = "/usr/bin/nc $(${machineIp}/bin/container-machine-ip %n) %p";
    User = "danruto";
    IdentityFile = "~/.ssh/dev-arch";
    IdentitiesOnly = "yes";
    HostKeyAlias = "dev-arch";
  };
}
