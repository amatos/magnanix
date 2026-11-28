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
  # TODO: set to the system drive's /dev/disk/by-id path before installing.
  device = "/dev/disk/by-id/CHANGE_ME";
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
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
