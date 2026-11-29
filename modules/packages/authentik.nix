# Aspect:    den.aspects.authentik (opt-in)
# Platforms: nixos
# Purpose:   authentik (identity provider: SSO, OAuth2/OIDC, SAML, LDAP), from
#            the upstream authentik-nix flake, behind nginx with TLS from the
#            `certbot` aspect. authentik-nix also sets up its PostgreSQL.
#            See documentation/mjolnir.md.
#
# Usage (in the host's nixos block; the host must also include `certbot` and
# list `local.authentik.host` in `local.certbot.fqdns`):
#   local.authentik.host = "auth.home.matos.cc";
#
# Notes:
# - authentik-nix does NOT follow our nixpkgs: its README warns a different
#   nixpkgs can break authentik's Python dependencies.
# - Secret: `hosts/<host>/authentik_env`, an environment file with at least
#   AUTHENTIK_SECRET_KEY=... (`openssl rand -base64 60 | tr -d '\n'`). Like
#   attic.push, authentik only turns on once that file is in amatos/secrets;
#   until then every build warns and the rest of the host still switches.
# - nginx: forceSSL on `local.authentik.host`, with the certificate certbot
#   copies to /etc/letsencrypt-certs/<host>/ (nginx joins `cert-readers` to read
#   it). Ports 80 and 443 are open. nginx fails to start until certbot has
#   issued that certificate. On a new host it gives up (start limit) before
#   then, so certbot-issue and certbot-renew clear nginx's failed state and
#   reload or (re)start it when they finish.
# - authentik's own listeners (9000/9443) stay closed in the firewall; nginx
#   reaches them over loopback.
# - Initial setup: browse to https://<host>/if/flow/initial-setup/ to set the
#   akadmin password.
{ inputs, ... }:
{
  flake-file.inputs.authentik-nix = {
    url = "github:nix-community/authentik-nix";
    # See the header: keep authentik, and its Python build inputs, on the
    # nixpkgs it was tested with.
    inputs.nixpkgs.autoFollow = false;
    inputs.pyproject-build-systems.inputs.nixpkgs.autoFollow = false;
    inputs.pyproject-nix.inputs.nixpkgs.autoFollow = false;
    inputs.uv2nix.inputs.nixpkgs.autoFollow = false;
  };

  den.aspects.authentik = {
    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.local.authentik;
        secret = "hosts/${config.networking.hostName}/authentik_env";
        # nix-secrets fails evaluation when an enabled secret has no file in the
        # storage, so authentik only exists once the secret is there.
        hasSecret = builtins.pathExists "${inputs.secrets}/${secret}.enc";
        certDir = "/etc/letsencrypt-certs/${cfg.host}";
      in
      {
        imports = [ inputs.authentik-nix.nixosModules.default ];

        options.local.authentik.host = lib.mkOption {
          type = lib.types.str;
          example = "auth.home.matos.cc";
          description = "FQDN nginx serves authentik under; certbot must issue a certificate for it.";
        };

        config = lib.mkMerge [
          {
            warnings =
              lib.optional (!hasSecret)
                "authentik: no `${secret}` in amatos/secrets, so authentik is disabled on this host. See modules/packages/authentik.nix.";
          }

          (lib.mkIf hasSecret {
            security.nix-secrets.secrets.${secret}.enable = true;

            services.authentik = {
              enable = true;
              environmentFile = config.security.nix-secrets.secrets.${secret}.path;
              nginx = {
                enable = true;
                inherit (cfg) host;
              };
            };

            systemd.services =
              lib.genAttrs [ "authentik" "authentik-worker" "authentik-migrate" ] (_: {
                restartTriggers = [ (config.local.nix-secrets.restartTrigger secret) ];
              })
              # The deploy hook only copies renewed certificates; reload nginx so
              # it serves them. On a new host nginx starts before the first
              # certificate exists, fails and hits its start limit, which
              # try-reload-or-restart leaves alone: clear the failure (`-`: not
              # failed is fine) and reload a running nginx or start a stopped one.
              // lib.genAttrs [ "certbot-renew" "certbot-issue" ] (_: {
                serviceConfig.ExecStartPost = [
                  "-${pkgs.systemd}/bin/systemctl reset-failed nginx.service"
                  "${pkgs.systemd}/bin/systemctl reload-or-restart nginx.service"
                ];
              });

            # TLS from certbot's copy instead of the module's ACME.
            services.nginx.virtualHosts.${cfg.host} = {
              # The module sets forceSSL = enableACME (false here).
              forceSSL = lib.mkForce true;
              sslCertificate = "${certDir}/fullchain.pem";
              sslCertificateKey = "${certDir}/privkey.pem";
            };
            users.users.nginx.extraGroups = [ "cert-readers" ];

            networking.firewall.allowedTCPPorts = [
              80
              443
            ];
          })
        ];
      };
  };
}
