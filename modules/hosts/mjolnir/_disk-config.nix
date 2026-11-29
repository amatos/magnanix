# Host:      mjolnir, disk layout (imported by mjolnir.nix; leading `_` keeps
#            import-tree from loading it as a flake module)
# Platform:  NixOS (disko)
# Purpose:   Mjolnir's system drive, partitioned by disko at install time:
#
#   ESP   1 GiB   vfat, /boot (systemd-boot)
#   root  rest    ext4, /
#
# Notes:
# - No LUKS: a headless server has to boot without someone typing a passphrase.
# - Refer to the drive by its /dev/disk/by-id path (`ls -l /dev/disk/by-id` in
#   the installer), never /dev/sda or /dev/nvme0n1. Disko wipes every disk it
#   declares, so only declare the system drive.
let
  device = "/dev/disk/by-id/nvme-ADATA_LEGEND_700_2N4629A88S2W";

  btrfsOptions = [
    "compress=zstd"
    "noatime"
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    inherit device;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = {
              "/root" = {
                mountpoint = "/";
                mountOptions = btrfsOptions;
              };
              "/home" = {
                mountpoint = "/home";
                mountOptions = btrfsOptions;
              };
              "/nix" = {
                mountpoint = "/nix";
                mountOptions = btrfsOptions;
              };
              "/swap" = {
                mountpoint = "/.swapvol";
                swap.swapfile.size = "4G";
              };
            };
          };
        };
      };
    };
  };
}
