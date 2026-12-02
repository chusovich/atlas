{ ... }:

{
  services.tailscale = {
    # Turns on IP forwarding, which subnet routing needs.
    useRoutingFeatures = "server";

    # Applied by tailscaled-set on every tailscaled start, including when
    # the node is already logged in.
    extraSetFlags = [
      "--advertise-routes=192.168.10.0/24"
    ];
  };

  # The nftables forward chain drops by default, so forwarded tailnet traffic
  # needs an explicit allow rule to reach the LAN.
  # Only tailnet -> LAN is allowed, so LAN devices can't start connections to tailnet addresses.
  networking.firewall.extraForwardRules = ''
    iifname "tailscale0" oifname "end0" ip daddr 192.168.10.0/24 accept
  '';
}
