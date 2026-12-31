# SSH client

`alberth`'s `~/.ssh/config` comes from `den.aspects.alberth.ssh` (`modules/users/alberth/ssh.nix`), which
`alberth` includes on every host. It starts from an empty config (`enableDefaultConfig = false`), sends a
keepalive every 2 minutes to every host (`ServerAliveInterval 120`) so NAT and firewalls don't drop idle sessions,
and adds these hosts:

| Host                             | Connects to            | User        |
| -------------------------------- | ---------------------- | ----------- |
| `github.com`                     | `github.com`           | `git`       |
| `tartvm`, `tartvm.home.matos.cc` | `tartvm.home.matos.cc` | `ephemeral` |
| `unifi`, `unifi.home.matos.cc`   | `unifi.home.matos.cc`  | `root`      |

`ssh tartvm` and `ssh unifi` work without relying on the DNS search domain, because `HostName` is always the fully
qualified name.

To add a host, add a `programs.ssh.settings."<patterns>"` entry. The attribute name becomes the `Host` line, so a
space-separated list matches several names.

## Key exchange

Every host gets `KexAlgorithms ^mlkem768x25519-sha256,sntrup761x25519-sha512`. The `^` moves ML-KEM, then
sntrup761, to the front of ssh's default list. Both are post-quantum key exchanges. Every other algorithm stays as a
fallback. In SSH the client's order decides which key exchange is used, so this is set on the client. It matters
on macOS: Apple's `/etc/ssh/crypto.conf` puts `ecdh-sha2-nistp256` first for both ssh and sshd. ssh keeps the
first value it reads, and `~/.ssh/config` is read before the system files, so this line wins. A server that doesn't
support ML-KEM still connects with a fallback.

## Agent forwarding

`ForwardAgent` is on only for magnanix's own long-lived hosts (fortuna, huginn, magnus, muninn and tenabrae), by
short, LAN and Tailscale name, so `git push` to GitHub works from them with the keys in 1Password. Other servers,
unifi included, never get the agent. To forward to another host, add it to `ownHosts` in `ssh.nix`. alberth's git
reaches GitHub over SSH only (see [git.md](git.md#github-over-ssh-only-alberth)), so on these hosts every GitHub
fetch, not just `git push`, needs the forwarded agent.

## GitHub's host keys

The same aspect puts GitHub's host keys in the system-wide known_hosts (`/etc/ssh/ssh_known_hosts`) on every host.
They are the keys GitHub publishes at <https://api.github.com/meta> (`ssh_keys`). Without them, the first `git pull`
on a host has to ask you to trust github.com's key. `update-all-magnanix` runs `deploy-magnanix` over a
non-interactive SSH session, where ssh can't ask, so it failed with "Host key verification failed". If GitHub ever
rotates its keys, update them in `ssh.nix` from that URL (`gh api meta --jq '.ssh_keys[]'`).

## 1Password SSH agent

On hosts that include `den.aspects._1password` (`modules/packages/1password/1password.nix`), a `Host *` block
sets `IdentityAgent` to 1Password's agent socket, and `~/.ssh/1Password/config` (1Password's SSH bookmarks) is
included at the top of the file. Turn the agent on in 1Password > Settings > Developer. On other hosts ssh uses its
default keys and agent.

## YubiKey SSH keys

magnus and fortuna each have a YubiKey that stays plugged in, holding a FIDO2 SSH key (`ed25519-sk`). The private key
can't leave the YubiKey. `~/.ssh/id_ed25519_sk` only points at it and is useless without that YubiKey. The public keys
are in alberth's `meta.authorizedKeys`, so every host accepts them.

`den.aspects.alberth.sshYubikey` (in `ssh.nix`), included by `alberth.commonDesktop`, adds the key as an `IdentityFile`
for the hosts in `ownHosts`. On macOS it also puts Nix's OpenSSH on `PATH`, because Apple's ssh has no built-in FIDO2
support. ssh tries 1Password's keys first and the YubiKey after them. The YubiKey needs a touch for each connection.

To set up a desktop or replace its YubiKey:

1. In a terminal on that machine (on Linux, logged in at the desktop, which is what gives you access to the YubiKey),
   make the key. It asks for the YubiKey's FIDO2 PIN if one is set, and a touch:

   ```sh
   nix shell nixpkgs#openssh -c ssh-keygen -t ed25519-sk -N "" -C "alberth@<host>-yubikey" -f ~/.ssh/id_ed25519_sk
   ```

2. Add `~/.ssh/id_ed25519_sk.pub` to `meta.authorizedKeys` in `modules/users/alberth/alberth.nix`, remove the old
   YubiKey's line, and deploy every host.

Check with `ssh -o IdentityAgent=none -o IdentitiesOnly=yes -i ~/.ssh/id_ed25519_sk muninn`, which leaves 1Password out.

## SSH server

Hosts that include `den.aspects.openssh` (`modules/packages/openssh.nix`) run an SSH server that only takes
public keys: on NixOS, NixOS's sshd with port 22 open; on macOS, Apple's sshd (Remote Login), with the settings in
`/etc/ssh/sshd_config.d/100-nix-darwin.conf`. On both:

| Setting                                | Value | Why                                                        |
| -------------------------------------- | ----- | ---------------------------------------------------------- |
| `PasswordAuthentication`               | `no`  | keys only                                                  |
| `KbdInteractiveAuthentication`         | `no`  | keys only                                                  |
| `PermitRootLogin`                      | `no`  | log in as yourself and use sudo                            |
| `PermitEmptyPasswords`                 | `no`  | belt and braces, in case password login is ever turned on  |
| `X11Forwarding`                        | `no`  | nothing here needs it                                      |
| `LoginGraceTime`                       | `30`  | drop connections that haven't logged in after 30 seconds   |
| `AllowUsers`                           | below | only accounts with SSH keys may log in                     |

`AllowUsers` lists every account except root that has keys in `users.users.<name>.openssh.authorizedKeys`:
`alberth` everywhere, plus `nix-ssh` on the [remote builders](remote-builders.md). A system account that somehow
gains a shell still can't log in. An account whose keys are set some other way (a hand-written
`~/.ssh/authorized_keys`) needs them in `users.users` too, or it's locked out. On a host where no account has keys,
there's no `AllowUsers` line.

On macOS, `/etc/ssh/sshd_config.d/099-kex.conf` sets `KexAlgorithms ^mlkem768x25519-sha256`. Apple's
`100-macos.conf` includes `/etc/ssh/crypto.conf`, which puts `ecdh-sha2-nistp256` first. sshd keeps the first value
it reads, so the file is numbered to sort before Apple's. The `^` moves ML-KEM, a post-quantum key exchange, to the
front and keeps every fallback. The client's order picks the algorithm, so this only sets what the server prefers.
NixOS already lists `mlkem768x25519-sha256` first by default, and its `sshd_config` has no `sshd_config.d`.

`MaxAuthTries` stays at sshd's default of 6. ssh offers the agent's keys one at a time, and with more keys in
1Password than the limit, the right one may never be tried; with key-only login, limiting tries gains little.

The `PermitEmptyPasswords`, `X11Forwarding`, `LoginGraceTime` and `AllowUsers` settings are adapted from
jpe-nix/nix-darwin's `modules/darwin/ssh-hardening.nix` (see [Credits](../README.md#credits)).
