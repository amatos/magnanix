# Aspect:    den.aspects.systemdBoot (included by base)
# Platforms: nixos
# Purpose:   UEFI boot with systemd-boot (newest 5 generations in the menu),
#            and /tmp as a tmpfs cleared on boot.
#
# Notes:
# - The EFI system partition must be mounted at /boot.
# - canTouchEfiVariables lets nixos-rebuild register the boot entry in the
#   firmware's NVRAM.
# - configurationLimit keeps the boot menu to the newest 5 generations. Each
#   kernel and initrd pair takes ~67 MB, so without a limit the ESP fills up
#   (muninn's is 500 MB) and the bootloader install fails.
{
  den.aspects.systemdBoot = {
    nixos = {
      boot = {
        loader = {
          systemd-boot = {
            enable = true;
            configurationLimit = 5;
          };
          efi.canTouchEfiVariables = true;
        };

        # Mount /tmp as a tmpfs and clear it on every boot
        tmp = {
          cleanOnBoot = true;
          useTmpfs = true;
        };
      };
    };
  };
}
