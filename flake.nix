{
  inputs = {
    # Rolling unstable branch. The -small variant gets updates sooner. The exact
    # revision is pinned in flake.lock.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable-small";
    # Shared server modules, pinned to a release tag. `follows` makes them use
    # the nixpkgs above instead of their own copy.
    nix-core = {
      url = "github:chusovich/nix-core/v2026.12.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, nix-core, ... }: {
    nixosConfigurations.atlas = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";

      modules = [
        # nix-core modules imported explicitly: docker (and beszel-agent,
        # which requires it) are deliberately excluded so dockerd's global
        # FORWARD DROP policy doesn't break LAN->WAN forwarding.
        # common: flakes, OpenSSH, basic tools, weekly GC, and the `admin` user.
        # admin's initialPassword is "password" unless it was changed on the host.
        nix-core.nixosModules.common
        # Node exporter on port 9100.
        nix-core.nixosModules.prometheus-exporters
        # Tailscale service (auth key, --ssh, tag:server). Routing is in tailscale-subnet-router.nix.
        nix-core.nixosModules.tailscale
        # Beszel monitoring agent, run as a native NixOS service.
        nix-core.nixosModules.beszel-agent-native
        ./configuration.nix
        ./hardware-configuration.nix

        ({ config, lib, pkgs, ... }:
        {
          # Node exporter (9100) is scoped to the LAN. Beszel's rule still points at
          # br0, which atlas doesn't have, so it matches nothing until nix-core can
          # drop it (chusovich/nix-core#19).
          custom.prometheusExporters.interfaces = [ "end0" ];
          custom.beszelAgent.interfaces = [ "br0" ];
        })

      ];
    };
  };
}
