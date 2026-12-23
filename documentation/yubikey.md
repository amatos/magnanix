# YubiKey

`den.aspects.cli.yubikey` (`modules/packages/yubikey.nix`, included by base) installs `ykman` everywhere and, on
NixOS, runs pcscd, the smartcard daemon. gpg's scdaemon (`disable-ccid`, `pcsc-shared`; see `modules/packages/gpg.nix`),
OpenSC, ykman and age-plugin-yubikey all reach the key through pcscd.

alberth's FIDO2 SSH keys don't use pcscd; see [YubiKey SSH keys](ssh.md#yubikey-ssh-keys).

## PIN prompts

On Linux desktops (hosts that include `alberth.linuxDesktop`), Home Manager's `services.gpg-agent` runs gpg-agent with
`pinentry-auto`, a wrapper in `modules/users/alberth/linux-desktop.nix`:

- gpg run in the desktop session (a terminal, git signing, Thunderbird) gets `pinentry-egui`, a Wayland dialog.
- gpg run over SSH gets `pinentry-curses` in the SSH terminal.

gpg-agent takes only one `pinentry-program`, and pinentry-egui has no terminal fallback, hence the wrapper. It works
because each `gpg` call sends the agent its own `WAYLAND_DISPLAY`, and an unset one isn't sent, so the choice follows
the `gpg` that asked, not the agent's login. Caveats:

- curses needs `GPG_TTY`, which Home Manager exports in bash, zsh and fish but not Nushell.
- If egui fails at the desktop, the request fails; it isn't retried with curses.

Headless hosts don't manage gpg-agent.

## The `pcsc` group

On NixOS, **a user must be in the `pcsc` group to use a YubiKey reliably.** Add it to the user's
`users.users.<username>.extraGroups` (alberth has it in `modules/users/alberth/alberth.nix`).

pcsc-lite asks polkit before letting a client use the reader, and its default policy allows only processes in the
active local login session. gpg-agent and scdaemon often run outside that session (Plasma starts apps in systemd user
scopes, and SSH logins aren't the active session), so without the group:

```text
$ gpg --card-status
gpg: selecting card failed: Service is not running
gpg: OpenPGP card not available: Service is not running
```

while `journalctl -u pcscd` shows `Process … is NOT authorized for action: access_pcsc`. The aspect adds a polkit rule
that lets members of `pcsc` use the reader (`org.debian.pcsc-lite.access_pcsc` and `access_card`) from any session.

After a user is added to the group, they need to log out and back in, then restart the agent:
`gpgconf --kill gpg-agent`.

## Why not every user

A polkit rule for every user covers every UID, system service accounts included, not just people. Any process on the
machine could then talk to a plugged-in YubiKey:

- The age identity sops uses (`preferredYubikeySerial`) needs no PIN or touch, so it could decrypt sops secrets.
- With `pcsc-shared`, once you enter the OpenPGP PIN, another client can sign or decrypt in the same card session
  without asking for it again.
- It could try wrong PINs until the card locks, which takes the admin PIN or PUK to undo.

So access is limited to the people who are in the group. It's a separate group rather than `wheel` so card access
doesn't depend on sudo rights.
