switch:
    sudo nixos-rebuild switch --flake .#atlas --target-host root@atlas --use-remote-sudo --option sandbox false --option filter-syscalls false --ask-elevate-password

test:
    sudo nixos-rebuild test --flake .#atlas --target-host root@atlas --use-remote-sudo --option sandbox false --option filter-syscalls false --ask-elevate-password

check:
    nix flake check --no-build
