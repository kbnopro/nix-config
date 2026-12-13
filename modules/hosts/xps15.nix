{ config, inputs, ... }: {
  flake-file.inputs.nixos-hardware.url = "github:NixOS/nixos-hardware/master";

  perSystem = {
    nixpkgs.config.allowUnfreePackages = [
      "intel-ocl"
    ];
  };

  flake.deploy.nodes.xps15 = {
    hostname = "kb-xps15";
    remoteBuild = true;
    sshUser = "khanhbui";
    sshOpts = [
      "-A"
    ];
    profiles.system = {
      user = "root";
      path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos config.flake.nixosConfigurations.xps15;
    };
  };

  nixos.configurations.xps15 = {
    module =
      nixosArgs@{
        pkgs,
        modulesPath,
        lib,
        ...
      }:
      {
        imports =
          with config.nixos.modules;
          [
            base
            nvidia-headless
            immich
          ]
          |> lib.concat [
            (modulesPath + "/installer/scan/not-detected.nix")
            config.users.khanhbui.nixos.base
            inputs.nixos-hardware.nixosModules.dell-xps-15-9510
            inputs.nixos-hardware.nixosModules.dell-xps-15-9510-nvidia
          ];

        system.stateVersion = "25.05"; # Did you read the comment?

        boot.initrd.availableKernelModules = [
          "xhci_pci"
          "thunderbolt"
          "vmd"
          "nvme"
          "uas"
          "sd_mod"
          "rtsx_pci_sdmmc"
        ];
        boot.initrd.kernelModules = [ ];
        boot.kernelModules = [ "kvm-intel" ];
        boot.extraModulePackages = [ ];

        fileSystems."/" = {
          device = "/dev/disk/by-uuid/f673ae67-6ea4-4ae8-9978-47140edd5246";
          fsType = "ext4";
        };

        fileSystems."/boot" = {
          device = "/dev/disk/by-uuid/142A-059F";
          fsType = "vfat";
          options = [
            "fmask=0022"
            "dmask=0022"
          ];
        };

        hardware.cpu.intel.updateMicrocode = lib.mkDefault nixosArgs.config.hardware.enableRedistributableFirmware;

        boot.loader.systemd-boot.enable = true;
        boot.loader.efi.canTouchEfiVariables = true;
        boot.loader.systemd-boot.configurationLimit = 5;
        boot.kernelPackages = pkgs.linuxPackages_latest;

        networking.interfaces.enp0s20f0u1c2 = {
          ipv4.addresses = [
            {
              address = "192.168.2.1";
              prefixLength = 24;
            }
          ];
        };
        networking.localCommands = ''
          ip neigh replace 192.168.2.2 lladdr 30:c5:99:25:20:e8 dev enp0s20f0u1c2 nud permanent
        '';

        services.openssh.publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOKwJ+LVbMQzb3AymdO6ofhOjME0Z6lxvf3ZDOX/jFX+ root@kb-xps15";

        # TODO: this might be moved to a dedicated module
        security.pam.sshAgentAuth.enable = true;
        services.tailscale.useRoutingFeatures = "server";
      };
  };

}
