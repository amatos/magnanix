# Aspects:   den.aspects.mail        (included by base, so every host)
#            den.aspects.mail.relay  (opt-in; the LAN's SMTP smart relays)
# Platforms: mail: nixos, darwin; relay: nixos
# Purpose:   Outgoing mail (cron output, `sendmail`, `mail`) with Postfix, sent
#            through the network's smart relays, which pass it on to Fastmail.
#
# Every host (mail):
# - Sends everything to the first of `local.mail.relayHosts` on port 25,
#   without authentication, using STARTTLS when the relay offers it, and to the
#   next one (`smtp_fallback_relay`) when it can't be reached. The relays are
#   muninn and then huginn (modules/den/_home-servers.nix): by default their
#   LAN names, smtp.home.matos.cc and smtp2.home.matos.cc (UniFi CNAMEs,
#   managed outside this flake); the `tailscale` aspect switches them to
#   muninn.ts.matos.cc and huginn.ts.matos.cc.
# - Rewrites every sender address (envelope and From header) to `address`, and
#   forwards local mail for root/postmaster there instead of an unread mailbox.
# - NixOS runs its own send-only Postfix (no smtpd listening, but the smtp
#   client transport added back, since nixpkgs drops it too), and installs GNU
#   mailutils for `mail -s` (s-nail is no longer in nixpkgs).
# - macOS keeps Apple's Postfix and its own /usr/bin/mail: activation sets only
#   the keys below in /etc/postfix/main.cf with `postconf -e`. A macOS update
#   can reset main.cf; the next switch puts them back.
#
# The relay (mail.relay):
# - Accepts mail from `relayClients` (localhost, LAN, tailnet) on port 25
#   (STARTTLS optional) and 465 (implicit TLS), only on the interfaces in
#   local.mail.relay.interfaces, and relays for no one else.
# - Rewrites the sender and From header of relayed mail too, because Fastmail
#   only accepts senders that are the account's identities (printers, routers
#   and NAS boxes send as anything).
# - Sends to smtp.fastmail.com:465, verifying its certificate, logging in with
#   the app password `fastmail_smtp_password` from the host's secrets file.
# - Has no fallback relay of its own: if Fastmail can't be reached, mail waits
#   in its queue rather than bouncing between the two relays.
# - Needs the `certbot` aspect with <host>.home.matos.cc among its FQDNs: it
#   serves that certificate on both ports. Until it's issued, port 25 works
#   without TLS and port 465 fails.
#
# Test: printf 'Subject: test\n\ntest\n' | sendmail root; then `mailq` should be
# empty. See documentation/mail.md.
let
  inherit (import ../den/_variables.nix) primaryEmail lanDomain lanSubnet;
  address = primaryEmail;
  relayPort = 25;

  servers = import ../den/_home-servers.nix;

  # Fastmail's submission server, with implicit TLS, and the account the relay
  # logs in as. Its app password is `fastmail_smtp_password` in the relay host's
  # secrets file (secrets/hosts/<host>.yaml).
  fastmail = "[smtp.fastmail.com]:465";
  fastmailUser = primaryEmail;

  # Clients the relay accepts mail from: itself, the LAN, and the tailnet.
  relayClients = [
    "127.0.0.0/8"
    "[::1]/128"
    lanSubnet
    "100.64.0.0/10" # Tailscale IPv4
    "[fd7a:115c:a1e0::]/48" # Tailscale IPv6
  ];

  # Shared by both platforms. The brackets stop Postfix looking up MX records
  # for the relay's name.
  relayhostFor = host: "[${host}]:${toString relayPort}";
  # Postfix's relayhost and smtp_fallback_relay for a list of relays, in order.
  relayhostsFor = hosts: {
    relayhost = relayhostFor (builtins.head hosts);
    fallback = map relayhostFor (builtins.tail hosts);
  };
  senderCanonical = "static:${address}";
in
{
  den.aspects.mail = {
    os =
      { lib, ... }:
      {
        options.local.mail.relayHosts = lib.mkOption {
          type = lib.types.nonEmptyListOf lib.types.str;
          default = map (s: s.relayLanName) servers;
          description = "SMTP smart relays that all outgoing mail is sent to (port 25, no authentication): the first, then the rest as fallbacks.";
        };
      };

    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        relays = relayhostsFor config.local.mail.relayHosts;
      in
      {
        # `mail -s "subject" root` for scripts. It submits through Postfix's
        # sendmail wrapper (nixpkgs' system-sendmail).
        environment.systemPackages = [ pkgs.mailutils ];

        services.postfix = {
          enable = true;
          rootAlias = address;
          # Defaults, so `mail.relay` can override them on the relay host.
          # Send-only: no smtpd on port 25. Local mail is submitted with sendmail.
          enableSmtp = lib.mkDefault false;
          settings.main = {
            relayhost = lib.mkDefault [ relays.relayhost ];
            smtp_fallback_relay = lib.mkDefault relays.fallback;
            sender_canonical_maps = [ senderCanonical ];
            # The module's default, stated because the relay doesn't require TLS.
            smtp_tls_security_level = lib.mkDefault "may";
          };
          # nixpkgs ties the smtp client transport to enableSmtp along with the
          # port 25 listener, so without this a send-only host has no way to reach
          # the relay ("connect to transport private/smtp", mail deferred).
          settings.master = lib.mkIf (!config.services.postfix.enableSmtp) {
            smtp = { };
          };
        };
      };

    darwin =
      { config, lib, ... }:
      let
        relays = relayhostsFor config.local.mail.relayHosts;
        # `inline:` needs no aliases file or `newaliases`. It comes before Apple's
        # /etc/aliases, so its root entry wins.
        settings = {
          inherit (relays) relayhost;
          smtp_fallback_relay = lib.concatStringsSep ", " relays.fallback;
          sender_canonical_maps = senderCanonical;
          smtp_tls_security_level = "may";
          alias_maps = "inline:{ root=${address} }, hash:/etc/aliases";
        };
      in
      {
        # Apple's master runs on demand (launchd starts it when mail is queued) and
        # exits when idle, so a reload is only needed if it happens to be running.
        system.activationScripts.postActivation.text = ''
          /usr/sbin/postconf -e ${
            lib.escapeShellArgs (lib.mapAttrsToList (name: value: "${name}=${value}") settings)
          }
          if /usr/sbin/postfix status >/dev/null 2>&1; then
            /usr/sbin/postfix reload >/dev/null 2>&1 || true
          fi
        '';
      };

    # The smart relay (NixOS). The host's own Postfix accepts mail on port 25 from
    # `relayClients` and sends it, and its own mail, to Fastmail. The host must also
    # include `certbot` and set `local.mail.relay.interfaces`.
    relay.nixos =
      { config, lib, ... }:
      let
        cfg = config.local.mail.relay;
        # The host's own LAN certificate, for every name clients use (smtp.home,
        # smtp2.home, the .ts names). Clients don't verify it
        # (smtp_tls_security_level = may), so any of its names will do.
        certDir = "/etc/letsencrypt-certs/${config.networking.hostName}.${lanDomain}";
        saslPasswords = config.sops.templates.postfix-sasl-passwords.path;
      in
      {
        options.local.mail.relay.interfaces = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          example = [
            "enp0s31f6"
            "tailscale0"
          ];
          description = "Network interfaces on which ports 25 and 465 are opened to relay clients.";
        };

        config = {
          sops.secrets.fastmail_smtp_password = { };
          # Postfix's SASL password table. Only root can read it; the smtp client
          # opens it before dropping privileges. `texthash` reads the file as is,
          # so it needs no `postmap`. Postfix restarts when it changes.
          sops.templates.postfix-sasl-passwords = {
            content = "${fastmail} ${fastmailUser}:${config.sops.placeholder.fastmail_smtp_password}\n";
            restartUnits = [ "postfix.service" ];
          };

          services.postfix = {
            enableSmtp = true;

            # Port 465 with implicit TLS, for clients that want it. The module adds
            # smtpd_tls_wrappermode = yes and smtpd_tls_security_level = encrypt.
            # Its default options require a SASL login, which this relay has no
            # server for, so these replace them: the same clients as port 25, and
            # no one else.
            enableSubmissions = true;
            submissionsOptions.smtpd_client_restrictions = "permit_mynetworks,reject";

            settings.main = {
              mynetworks = relayClients;
              # Rewrite the From header of relayed mail too (by default Postfix only
              # rewrites headers of mail submitted on this host), so Fastmail
              # accepts mail from the printer, router and NAS.
              local_header_rewrite_clients = [
                "permit_inet_interfaces"
                "permit_mynetworks"
              ];

              relayhost = [ fastmail ];
              # Not the other relay: see Notes.
              smtp_fallback_relay = [ ];
              smtp_tls_wrappermode = true;
              # Encrypt, and check the certificate is valid for smtp.fastmail.com.
              smtp_tls_security_level = "secure";
              smtp_sasl_auth_enable = true;
              smtp_sasl_password_maps = [ "texthash:${saslPasswords}" ];
              smtp_sasl_security_options = [ "noanonymous" ];

              # TLS for clients, once certbot has issued the certificate. Until then,
              # port 25 logs a warning and accepts mail without TLS, and port 465
              # can't complete a TLS handshake.
              smtpd_tls_chain_files = [
                "${certDir}/privkey.pem"
                "${certDir}/fullchain.pem"
              ];
            };
          };

          networking.firewall.interfaces = lib.genAttrs cfg.interfaces (_: {
            allowedTCPPorts = [
              relayPort
              465
            ];
          });
        };
      };
  };
}
