# Aspect:    den.aspects.unattendedBoot (included by fortuna, huginn and muninn)
# Platforms: nixos
# Purpose:   Lets a host recover from a bad generation without its console:
#            failed boots reboot instead of waiting at a console, and after 3 of
#            them systemd-boot falls back to an older generation.
#
# Notes:
# - Needs systemd-boot (den.aspects.systemdBoot, from base).
# - Only new generations are counted. One is marked good at
#   boot-complete.target, which no service is tied to: a boot that comes up
#   without network or sshd still counts as good.
# - The watchdog needs a hardware watchdog (/dev/watchdog0). It catches a hung
#   kernel or systemd, not a single stuck service, and only from stage 2 on.
# - Without emergency mode, a failed mount in stage 2 doesn't stop the boot, so
#   SSH still comes up.
# - The disk must unlock without a passphrase (no LUKS on these hosts), or every
#   boot waits at the prompt.
{
  den.aspects.unattendedBoot = {
    nixos = {
      boot = {
        loader.systemd-boot.bootCounting.enable = true;

        kernelParams = [
          # Reboot 30 seconds after a kernel panic
          "panic=30"
          # Panic, and so reboot, when the initrd fails (no root filesystem, say)
          "boot.panic_on_fail"
        ];
      };

      systemd = {
        enableEmergencyMode = false;
        # The hardware resets the machine if systemd stops responding this long
        settings.Manager.RuntimeWatchdogSec = "60s";
      };
    };
  };
}
