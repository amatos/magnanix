# Mail

Every host sends mail (cron output, `sendmail`, `mail`) through the network's SMTP smart relays, using
`den.aspects.mail` (`modules/packages/mail.nix`), which `base` includes. The relays are muninn and, as its fallback,
huginn, which pass the mail on to Fastmail (see [The relay](#the-relay)). Other hosts only send; nothing on them listens
for mail from the network. Reading mail is covered in [Thunderbird](thunderbird.md).

- **Relays:** `smtp.home.matos.cc` (muninn) as `relayhost` and `smtp2.home.matos.cc` (huginn) as
  `smtp_fallback_relay`, used when muninn can't be reached. Both are UniFi CNAMEs, managed outside this flake. On
  hosts that include `den.aspects.tailscale` they are `muninn.ts.matos.cc` and `huginn.ts.matos.cc` instead
  (`ts.matos.cc` only holds the records generated from Tailscale, so it has no `smtp` names); the `tailscale`
  aspect makes the switch by setting `local.mail.relayHosts`. Mail goes to port 25 without authentication, using
  STARTTLS when the relay offers it.
- **Addresses:** every sender address is rewritten to `primaryEmail` (set in `modules/den/_variables.nix`), and local
  mail for `root` (and `postmaster`) is forwarded there.
- **NixOS** runs Postfix from `services.postfix`, with no `smtpd` on port 25 (except on the relay). `enableSmtp = false`
  also drops the outgoing `smtp` transport from `master.cf` in nixpkgs, so the aspect adds it back. It installs GNU
  mailutils for the `mail` command (s-nail is no longer in nixpkgs). macOS has its own `/usr/bin/mail`.
- **macOS** keeps Apple's Postfix. Each switch sets `relayhost`, `smtp_fallback_relay`, `sender_canonical_maps`, `smtp_tls_security_level`
  and `alias_maps` in `/etc/postfix/main.cf` with `postconf -e` and leaves the rest of the file alone. A macOS update
  can reset `main.cf`; the next switch puts the keys back.

To test it, run `printf 'Subject: test\n\ntest\n' | sendmail root` and check that the queue is empty with `mailq`.
On NixOS, `journalctl -u postfix` shows why a message is stuck. `connect to transport private/smtp: No such file
or directory` with `status=deferred (mail transport unavailable)` means `master.cf` has no `smtp` transport (see
NixOS above). Once the host is switched to a fixed config, `sudo postqueue -f` sends the deferred mail.

To send from a script, pipe the body to `mail`; `root` is forwarded to `primaryEmail`:

```sh
out=$(some-job 2>&1); status=$?
printf '%s\n' "$out" | mail -s "some-job on $(hostname): exit $status" root
```

`mail` exits 0 once Postfix has queued the message, not when it's delivered: use `mailq` (or the journal) to check
delivery.

**Tailscale:** on macOS, the `tailscale` aspect installs the App Store app through `homebrew.masApps`, so you have to be
signed in to the App Store. On NixOS, log in to the tailnet once with `sudo tailscale up`.

## The relay

`den.aspects.mail.relay` (in `mail.nix`) turns the host's own Postfix into a relay, on muninn and huginn:

- **Accepts** mail without authentication from the LAN (`lanSubnet` in `modules/den/_variables.nix`, `10.0.4.0/22`), the
  tailnet (`100.64.0.0/10`, `fd7a:115c:a1e0::/48`) and the host itself, and relays it for no one else. It listens on
  port 25 (STARTTLS optional) and on port 465 (implicit TLS required). Both ports are open only on the interfaces in
  `local.mail.relay.interfaces`, set in the relay host's file.
- **Rewrites** the envelope sender and `From:` header of everything it relays to `primaryEmail`, including mail
  from devices like the printer, router and NAS, because Fastmail only accepts senders that are the account's
  identities.
- **Sends** everything, its own mail included, to `smtp.fastmail.com:465` with implicit TLS, checking Fastmail's
  certificate, and logs in as `primaryEmail` with an app password. It has no fallback relay of its own: if
  Fastmail can't be reached, mail waits in its queue instead of bouncing between the two relays.
- **Uses its own `<host>.home.matos.cc` certificate for TLS** on both ports, so the host must include `certbot`
  with that name in `local.certbot.fqdns`, which it is by default. Clients get it whichever name they connect by. The
  Nix hosts don't check it, but a device on port 465 that verifies the name has to use `muninn.home.matos.cc` (or
  `huginn.home.matos.cc`). Until certbot has issued the certificate, port 25 accepts mail without TLS (and logs a
  warning), and port 465 fails.

Each relay has its own app password, `fastmail_smtp_password` in `hosts/<host>.yaml`, which only that host and the
YubiKeys can decrypt. sops-nix writes it into Postfix's SASL password table at
`/run/secrets/rendered/postfix-sasl-passwords` (root only), and Postfix restarts when it changes. To replace
it, create a new app password in Fastmail's settings (Privacy & Security), paste it in with
`sops hosts/<host>.yaml`, push and lock it (see [Secrets](secrets.md#editing)), and
switch the host.
