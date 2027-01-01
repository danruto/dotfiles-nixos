MAKEFILE_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

NIXADDR ?= unset
NIXPORT ?= 22

# Same as inside `flake.nix`
NIXUSER ?= danruto
# Profile comes from the untracked config.local.nix (see config.local.nix.sample),
# or the hostname when that file is missing
PROFILE := $(or $(shell grep 'profile = ' config.local.nix 2>/dev/null | sed -E 's/.*profile = "([^"]+)".*/\1/'),$(shell hostname -s))

SSH_OPTIONS=-o PubkeyAuthentication=no -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no
UNAME := $(shell uname)
ARCH := $(shell uname -m)

help:
	@echo "Detected configuration:"
	@echo "  Profile: $(PROFILE)"
	@echo "  OS: $(UNAME)"
	@echo "  Architecture: $(ARCH)"
ifeq ($(UNAME), Darwin)
ifeq ($(ARCH), arm64)
	@echo "  Will use: darwinConfigurations.$(PROFILE)"
else
	@echo "  Will use: darwinConfigurations.$(PROFILE)-x86"
endif
else
	@echo "  Will use: nixosConfigurations.$(PROFILE)"
endif
	@echo ""
	@echo "Available targets:"
	@echo "  make switch - Build and switch to the detected configuration"
	@echo "  make help   - Show this help message"

vm/help:
	echo "sudo -i; passwd. Set to root."
	echo "export NIXADDR = $(ifconfig of vm); make vm/bootstrap/$(step)"

# Bootstrap based on: https://github.com/mitchellh/nixos-config/blob/main/Makefile
vm/bootstrap/0:
	ssh $(SSH_OPTIONS) -p$(NIXPORT) root@$(NIXADDR) " \
		parted /dev/sda -- mklabel gpt; \
		parted /dev/sda -- mkpart primary 512MB -8GB; \
		parted /dev/sda -- mkpart primary linux-swap -8GB 100\%; \
		parted /dev/sda -- mkpart ESP fat32 1MB 512MB; \
		parted /dev/sda -- set 3 esp on; \
		sleep 1; \
		mkfs.ext4 -L nixos /dev/sda1; \
		mkswap -L swap /dev/sda2; \
		mkfs.fat -F 32 -n boot /dev/sda3; \
		sleep 1; \
		mount /dev/disk/by-label/nixos /mnt; \
		mkdir -p /mnt/boot; \
		mount /dev/disk/by-label/boot /mnt/boot; \
		nixos-generate-config --root /mnt; \
		sed --in-place '/system\.stateVersion = .*/a \
			# nix.package = pkgs.git;\n \
			nix.extraOptions = \"experimental-features = nix-command flakes\";\n \
			services.openssh.enable = true;\n \
			services.openssh.settings.PasswordAuthentication = true;\n \
			services.openssh.settings.PermitRootLogin = \"yes\";\n \
			users.users.root.initialPassword = \"root\";\n \
		' /mnt/etc/nixos/configuration.nix; \
		nixos-install --no-root-passwd && shutdown -h now; \
	"

vm/bootstrap/1:
	NIXUSER=root $(MAKE) vm/copy
	# NIXUSER=root $(MAKE) vm/git_update
	NIXUSER=root $(MAKE) vm/switch
	$(MAKE) vm/secrets
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR) " \
		sudo reboot; \
	"

vm/bootstrap/2:
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR) " \
		nix profile list; \
		home-manager switch -b backup --flake /nix-config#danruto@orb-arch; \
	"

vm/bootstrap/u:
	NIXUSER=root $(MAKE) vm/copy
	NIXUSER=root $(MAKE) vm/switch

# copy our secrets into the VM
vm/secrets:
	# SSH keys
	rsync -av -e 'ssh $(SSH_OPTIONS)' \
		--exclude='environment' \
		$(HOME)/.ssh/ $(NIXUSER)@$(NIXADDR):~/.ssh
	rsync -av -e 'ssh $(SSH_OPTIONS)' \
		--exclude='environment' \
		$(HOME)/.config/gh/ $(NIXUSER)@$(NIXADDR):~/.config/gh

# copy the Nix configurations into the VM.
vm/copy:
	rsync -av -e 'ssh $(SSH_OPTIONS) -p$(NIXPORT)' \
		--exclude='vendor/' \
		--exclude='.git/' \
		--exclude='.git-crypt/' \
		--exclude='iso/' \
		--rsync-path="sudo rsync" \
		$(MAKEFILE_DIR)/ $(NIXUSER)@$(NIXADDR):/nix-config
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR) " \
	    cp /etc/nixos/hardware-configuration.nix /nix-config/hosts/$(PROFILE) \
	"

vm/git_update:
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR) " \
	    cd /nixos-config; git add --all; \
	"

# run the nixos-rebuild switch command. This does NOT copy files so you
# have to run vm/copy before.
vm/switch:
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR) " \
		sudo NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1 nixos-rebuild switch --flake \"/nix-config#$(PROFILE)\" --show-trace \
	"

vm/ssh:
	ssh $(SSH_OPTIONS) -p$(NIXPORT) $(NIXUSER)@$(NIXADDR)

switch:
ifeq ($(UNAME), Darwin)
	@echo "Building for profile: $(PROFILE) on $(UNAME) $(ARCH)"
ifeq ($(ARCH), arm64)
	@echo "Using ARM64 (Apple Silicon) configuration"
	nix build ".#darwinConfigurations.$(PROFILE).system" --show-trace
	sudo ./result/sw/bin/darwin-rebuild activate
else
	@echo "Using x86_64 (Intel) configuration"
	nix build ".#darwinConfigurations.$(PROFILE)-x86.system" --show-trace
	sudo ./result/sw/bin/darwin-rebuild activate
endif
else
	@echo "Building for profile: $(PROFILE) on NixOS"
	set -o pipefail; sudo NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1 nixos-rebuild switch --flake ".#$(PROFILE)" --show-trace --keep-going \
		--log-format internal-json -v |& nom --json
endif

norb:
	sudo nixos-rebuild switch --flake .#$(PROFILE)

hm/switch:
	ulimit -n 8192; nix run home-manager/release-26.05 -- switch --flake '.#danruto@orb-arch'

hm2/switch:
	ulimit -n 8192; nix run home-manager/release-26.05 -- switch --flake '.#danruto@dev-arch'

# Bump the hand-pinned upstream packages. `make bump PKG="pig opencode"` for a subset.
bump:
	./scripts/bump $(PKG)

# Normalize all AI JSON configs with sorted keys.
fmt/settings:
	find user/apps/ai/configs -type f -name '*.json' -exec sh -c '\
		for file do \
			jq -S . "$$file" > "$$file.tmp" && \
				mv "$$file.tmp" "$$file" || exit 1; \
		done' sh {} +

.PHONY: bump help switch norb hm/switch hm2/switch fmt/settings vm/help vm/bootstrap/0 vm/bootstrap/1 vm/bootstrap/2 vm/bootstrap/u vm/secrets vm/copy vm/git_update vm/switch vm/ssh
