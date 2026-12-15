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
  # nix-core's common module caps systemd-boot at 10 generations. atlas uses
  # extlinux, so that cap doesn't apply here. extlinux keeps its own limit (default 20).
  
  # Define hostname
  networking.hostName = "atlas";

  # WAN is the USB ethernet adapter, LAN is the built-in end0.
  # The link rule names the USB adapter by MAC so the WAN config below always matches it.
  systemd.network.links."10-wan" = {
    matchConfig.MACAddress = "c8:a3:62:65:77:ab";
    linkConfig.Name = "enp1s0u1c2";
  };

  # systemd-networkd configures the WAN and LAN interfaces below.
  networking.useNetworkd = true;
  networking.useDHCP = false;
  networking.wireless.enable = false;

  # Fallback resolver for the router itself; tailscaled (MagicDNS) overrides
  # this while Tailscale is up.
  networking.nameservers = [ "1.1.1.1" "9.9.9.9" ];

  # WAN address comes from the ISP's DHCP server.
  systemd.network.networks."10-wan" = {
    matchConfig.Name = "enp1s0u1c2";
    networkConfig = {
      DHCP = "ipv4";
      # IPv6 is not used: WAN router advertisements are ignored and the LAN has
      # no IPv6 configuration.
      IPv6AcceptRA = false;
    };
  };

  # LAN gateway. Clients get addresses from AdGuard's DHCP server (adguard.nix).
  systemd.network.networks."20-lan" = {
    matchConfig.Name = "end0";
    address = [ "192.168.10.1/24" ];
    networkConfig.IPv6AcceptRA = false;
  };

  # Lets the router forward packets between interfaces. NAT and subnet routing need this.
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

  # Lets admin copy unsigned locally built closures during deploys.
  nix.settings.trusted-users = [ "root" "admin" ];

  # nftables provides the firewall and NAT. filterForward below requires it.
  networking.nftables.enable = true;

  # Masquerade LAN traffic (end0) out the WAN, so LAN devices share the ISP-assigned address.
  networking.nat = {
    enable = true;
    externalInterface = "enp1s0u1c2";
    internalInterfaces = [ "end0" ];
  };

  # Traffic to the router is dropped unless a port is opened per interface below.
  networking.firewall = {
    enable = true;
    # Everything arriving over Tailscale is accepted, so SSH, the AdGuard UI,
    # and the exporter work over the tailnet without extra rules.
    trustedInterfaces = [ "tailscale0" ];
    # LAN ports: 22 SSH, 53 DNS, 67 DHCP. AdGuard's web UI (3000) is opened in
    # adguard.nix. The node exporter (9100) is opened on end0 by nix-core (flake.nix).
    interfaces.end0 = {
      # SSH stays reachable on the LAN as a fallback path if Tailscale is down.
      allowedTCPPorts = [ 22 53 ];
      allowedUDPPorts = [ 53 67 ];
    };
    # Forwarded packets are dropped unless a rule allows them. NAT allows LAN -> WAN,
    # and tailscale-subnet-router.nix allows tailnet -> LAN.
    filterForward = true;
    # DHCP client replies on the WAN, scoped to source port 67 instead of
    # opening dport 68 to any source.
    extraInputRules = ''iifname "enp1s0u1c2" udp sport 67 udp dport 68 accept'';
  };

  # SSH is reachable over Tailscale (trustedInterfaces above) and on the LAN
  # (port 22 on end0 in the firewall above), never on the WAN.
  services.openssh.openFirewall = false;

  # Allow direct UDP connections to the tailnet instead of relaying via DERP.
  # This opens UDP 41641 on every interface, including the WAN.
  services.tailscale.openFirewall = true;

  # Deploys run over Tailscale SSH, and restarting tailscaled mid-activation
  # kills that session. The updated tailscaled takes effect on the next reboot.
  systemd.services.tailscaled.restartIfChanged = false;

  # mkForce keeps other modules from opening 9100 globally.
  # Opened on end0 above, not globally.
  services.prometheus.exporters.node = {
    openFirewall = lib.mkForce false;
    firewallFilter = lib.mkForce null;
  };

  # Hardware watchdog (bcm2835). systemd feeds /dev/watchdog while running, so a
  # hung system resets itself. RebootWatchdogSec covers a stuck reboot or shutdown.
  systemd.settings.Manager = {
    RuntimeWatchdogSec = "30s";
    RebootWatchdogSec = "3min";
  };

  # Compressed in-memory swap (zram) with the NixOS defaults. Keeps memory
  # pressure off the SD card. swapDevices stays empty, so there is no disk swap.
  zramSwap.enable = true;

  # The NixOS state version this machine was installed with. Set it once and
  # leave it alone when upgrading. It does not control the NixOS version.
  system.stateVersion = "26.05"; 
}
