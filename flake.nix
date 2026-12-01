{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable-small";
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
        nix-core.nixosModules.common
        nix-core.nixosModules.prometheus-exporters
        nix-core.nixosModules.tailscale
        nix-core.nixosModules.beszel-service-native
        ./configuration.nix
        ./hardware-configuration.nix

        {
          { config, lib, pkgs, ...}:
          {
            custom.prometheusExporters.interfaces = [ "br0" ];
            custom.beszelAgent.interfaces = [ "br0" ];
          }
        };

      ];
    };
  };
}
