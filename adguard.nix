{ ... }:

{
  services.adguardhome = {
    enable = true;
    # Config comes only from this file. Changes made in the web UI are discarded on restart.
    mutableSettings = false;
    # Don't open the web port on every interface. end0 is opened below.
    openFirewall = false;

    settings = {
      # Web UI on all addresses. The firewall limits it to the LAN and tailnet.
      http.address = "0.0.0.0:3000";

      users = [
        {
          name = "admin";
          # bcrypt hash, e.g. from: htpasswd -nBC 10 admin
          # The hash is stored in the world-readable Nix store, so use a strong password.
          password = "$2y$10$TiURd6e54giEbMeTEzcERegq5IV7dNAS1DMEMEcEHVECLKzKFzgwK";
        }
      ];

      dns = {
        # Answers only on the LAN gateway address. Tailnet clients reach it through the subnet route.
        bind_hosts = [ "192.168.10.1" ];
        port = 53;
        # Encrypted (DNS-over-HTTPS) upstreams.
        upstream_dns = [
          "https://dns.cloudflare.com/dns-query"
          "https://dns.quad9.net/dns-query"
        ];
        # Plain-IP resolvers used only to look up the upstream hostnames above.
        bootstrap_dns = [ "1.1.1.1" "9.9.9.9" ];
      };

      dhcp = {
        enabled = true;
        interface_name = "end0";
        # DHCP clients that send a hostname are registered as <name>.lan.
        local_domain_name = "lan";
        dhcpv4 = {
          gateway_ip = "192.168.10.1";
          subnet_mask = "255.255.255.0";
          # Dynamic pool. Give static hosts addresses outside .100-.200.
          range_start = "192.168.10.100";
          range_end = "192.168.10.200";
          lease_duration = 86400;
          # Before leasing an address, ping it and wait this long. No reply means it's free.
          icmp_timeout_msec = 1000;
        };
        # IPv6 is not served. The LAN is IPv4-only.
        dhcpv6.enabled = false;
      };
    };
  };

  # Web UI on the LAN. Tailnet access comes from trustedInterfaces in configuration.nix.
  networking.firewall.interfaces.end0.allowedTCPPorts = [ 3000 ];

  # AdGuard binds DNS to 192.168.10.1 and DHCP to end0, so start only after
  # end0 exists and networkd has configured it. The module already restarts
  # every 10s, which stays under its start limit.
  systemd.services.adguardhome = {
    after = [ "sys-subsystem-net-devices-end0.device" "systemd-networkd.service" ];
    wants = [ "sys-subsystem-net-devices-end0.device" ];
  };
}
