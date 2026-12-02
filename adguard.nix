{ ... }:

{
  services.adguardhome = {
    enable = true;
    mutableSettings = false;
    openFirewall = false;

    settings = {
      http.address = "0.0.0.0:3000";

      users = [
        {
          name = "admin";
          # bcrypt hash, e.g. from: htpasswd -nBC 10 admin
          password = "$2y$10$TiURd6e54giEbMeTEzcERegq5IV7dNAS1DMEMEcEHVECLKzKFzgwK";
        }
      ];

      dns = {
        bind_hosts = [ "192.168.10.1" ];
        port = 53;
        upstream_dns = [
          "https://dns.cloudflare.com/dns-query"
          "https://dns.quad9.net/dns-query"
        ];
        bootstrap_dns = [ "1.1.1.1" "9.9.9.9" ];
      };

      dhcp = {
        enabled = true;
        interface_name = "end0";
        local_domain_name = "lan";
        dhcpv4 = {
          gateway_ip = "192.168.10.1";
          subnet_mask = "255.255.255.0";
          range_start = "192.168.10.100";
          range_end = "192.168.10.200";
          lease_duration = 86400;
          icmp_timeout_msec = 1000;
        };
        dhcpv6.enabled = false;
      };
    };
  };

  networking.firewall.interfaces.end0.allowedTCPPorts = [ 3000 ];

  # AdGuard binds DNS to 192.168.10.1 and DHCP to end0, so start only after
  # end0 exists and networkd has configured it. The module already restarts
  # every 10s, which stays under its start limit.
  systemd.services.adguardhome = {
    after = [ "sys-subsystem-net-devices-end0.device" "systemd-networkd.service" ];
    wants = [ "sys-subsystem-net-devices-end0.device" ];
  };
}
