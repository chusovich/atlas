{ ... }:

{
  services.tailscale = {
    useRoutingFeatures = "server";

    # Applied by tailscaled-autoconnect, which only runs when
    # services.tailscale.authKeyFile is set (see nix-core's tailscale module).
    extraUpFlags = [
      "--advertise-routes=192.168.10.0/24"
    ];
  };
}
