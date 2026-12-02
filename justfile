# --option sandbox false / filter-syscalls false turn off build sandboxing and syscall
# filtering. The repo doesn't say why, so test removing them before relying on them.
# --use-remote-sudo and --ask-elevate-password only matter when the SSH user isn't root.

# Build locally, copy to root@atlas, activate now, and make it the default boot entry.
switch:
    sudo nixos-rebuild switch --flake .#atlas --target-host root@atlas --use-remote-sudo --option sandbox false --option filter-syscalls false --ask-elevate-password

# Build and activate now without changing the boot default. A reboot returns to the last switched generation.
test:
    sudo nixos-rebuild test --flake .#atlas --target-host root@atlas --use-remote-sudo --option sandbox false --option filter-syscalls false --ask-elevate-password

# Evaluate the flake without building, to catch config errors quickly.
check:
    nix flake check --no-build
