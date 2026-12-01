{ config, lib, pkgs, ... }:

{
  imports =
    [ 
      ./hardware-configuration.nix
      ./adguard.nix
      ./tailscale-subnet-router.nix
    ];

  # Use the extlinux boot loader. (NixOS wants to enable GRUB by default)
  boot.loader.grub.enable = false;
  
  # Enables the generation of /boot/extlinux/extlinux.conf
  boot.loader.generic-extlinux-compatible.enable = true;
  
  # Define hostname
  networking.hostName = "atlas";

  # WAN is the USB ethernet adapter, LAN is the built-in end0.
  systemd.network.links."10-wan" = {
    matchConfig.MACAddress = "c8:a3:62:65:77:ab";
    linkConfig.Name = "enp1s0u1c2";
  };

  networking.useNetworkd = true;
  networking.useDHCP = false;
  networking.wireless.enable = false;

  # Fallback resolver for the router itself; tailscaled (MagicDNS) overrides
  # this while Tailscale is up.
  networking.nameservers = [ "1.1.1.1" "9.9.9.9" ];

  systemd.network.networks."10-wan" = {
    matchConfig.Name = "enp1s0u1c2";
    networkConfig = {
      DHCP = "ipv4";
      IPv6AcceptRA = false;
    };
  };

  systemd.network.networks."20-lan" = {
    matchConfig.Name = "end0";
    address = [ "192.168.10.1/24" ];
    networkConfig.IPv6AcceptRA = false;
  };

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Lets admin copy unsigned locally built closures during deploys.
  nix.settings.trusted-users = [ "root" "admin" ];

  networking.nftables.enable = true;

  networking.nat = {
    enable = true;
    externalInterface = "enp1s0u1c2";
    internalInterfaces = [ "end0" ];
  };

  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    interfaces.end0 = {
      # SSH stays reachable on the LAN as a fallback path if Tailscale is down.
      allowedTCPPorts = [ 22 53 9100 ];
      allowedUDPPorts = [ 53 67 ];
    };
    filterForward = true;
    # DHCP client replies on the WAN, scoped to source port 67 instead of
    # opening dport 68 to any source.
    extraInputRules = ''iifname "enp1s0u1c2" udp sport 67 udp dport 68 accept'';
  };

  # SSH is reachable over Tailscale (trustedInterfaces above) and on the LAN
  # (port 22 on end0 in the firewall above), never on the WAN.
  services.openssh.openFirewall = false;

  # Allow direct UDP connections to the tailnet instead of relaying via DERP.
  services.tailscale.openFirewall = true;

  # Deploys run over Tailscale SSH, and restarting tailscaled mid-activation
  # kills that session. The updated tailscaled takes effect on the next reboot.
  systemd.services.tailscaled.restartIfChanged = false;

  # Opened on end0 above, not globally.
  services.prometheus.exporters.node = {
    openFirewall = lib.mkForce false;
    firewallFilter = lib.mkForce null;
  };

  system.stateVersion = "26.05"; 

}
