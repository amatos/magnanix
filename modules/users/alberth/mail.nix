# User:      alberth (den.aspects.alberth.mail)
# Platforms: home-manager, darwin (through thunderbird.externalGnupg)
# Purpose:   alberth's Fastmail account in Thunderbird (mail, calendars and
#            contacts), signing and decrypting with the GPG key on their YubiKey.
#
# Notes:
# - Opt-in per host: included from den.aspects.<host>.provides.alberth.
# - Sign-in is OAuth (xoauth2): Thunderbird opens Fastmail's login page the
#   first time and stores the token itself. No app password is needed. CalDAV
#   and CardDAV use the same OAuth sign-in.
# - Mail is stored as maildir (one file per message) instead of Thunderbird's
#   default mbox (one file per folder). This only applies to accounts created
#   with it: switching an existing account's store means letting Thunderbird
#   convert it (Account Settings > Server Settings > Message Storage), not
#   changing the pref.
# - Calendars are keyed by their Fastmail ID, because Home Manager derives
#   Thunderbird's internal calendar ID from the attribute name; their display
#   names are set separately and can change freely.
# - OpenPGP uses GnuPG (thunderbird.externalGnupg) with meta.gpgKey. Import
#   the public key (DF4B82FB8E5B6CC6.pub.asc) once in Thunderbird's OpenPGP Key
#   Manager. Unencrypted mail is signed, with the public key attached.
#   Encryption isn't on by default, but the thunderbird aspect turns it on
#   when every recipient has a key.
# - The signature is HTML, appended to new messages.
# - Web searches from Thunderbird go to Kagi (enterprise policy, so it applies
#   to the whole app). Thunderbird sets it as the default once, so picking
#   another engine in Settings sticks.
# - On macOS messages are shown and composed in SF Pro Display, which isn't
#   part of macOS and isn't installed by this repo: install it from Apple.
# - Add-ons are force-installed through enterprise policy (ExtensionSettings),
#   from addons.thunderbird.net, and update themselves from there. They can be
#   disabled in the Add-ons Manager but not removed. None of them reads
#   settings from policy, so their settings are made in the add-ons themselves.
#   SmartTemplates and Owl for Exchange need a paid license after their trial.
{ den, lib, ... }:
let
  inherit (den.aspects.alberth) meta;

  # Add-on ID (from its manifest) -> slug on addons.thunderbird.net.
  addons = {
    "sendlater3@kamens.us" = "send-later-3"; # Send Later
    "{8845E3B3-E8FB-40E2-95E9-EC40294818C4}" = "quicktext"; # Quicktext
    "smarttemplate4@thunderbird.extension" = "smarttemplate4"; # SmartTemplates
    "mailmerge@example.net" = "mail-merge"; # Mail Merge
    "{2ab1b709-ba03-4361-abf9-c50b964ff75d}" = "signature-switch"; # Signature Switch
    "languagetool-mailextension@languagetool.org" = "grammar-and-spell-checker"; # LanguageTool
    "expressionsearch@opto.one" = "expression-search-ng"; # Expression Search NG
    "gconversation@xulforum.org" = "gmail-conversation-view"; # Thunderbird Conversations
    "AutoarchiveReloaded@brummolix.addons.mozilla.org" = "autoarchivereloaded"; # AutoarchiveReloaded
    "{a300a000-5e21-4ee0-a115-9ec8f4eaa92b}" = "removedupes"; # Remove Duplicate Messages
    "owl@beonex.com" = "owl-for-exchange"; # Owl for Exchange
    "dkim_verifier@pl" = "dkim-verifier"; # DKIM Verifier
    "hdrtoolslite@dillinger" = "header-tools-improved"; # Header Tools Improved
  };

  maildirStore = "@mozilla.org/msgstore/maildirstore;1";

  # Fastmail calendar ID -> name shown in Thunderbird. The IDs come from a
  # PROPFIND of https://caldav.fastmail.com/dav/calendars/user/<email>/ (the
  # Inbox and Outbox collections there are for scheduling, not calendars).
  # Left out: 2BBCCE76-3DB1-4EC7-A9C7-202FEA054152 (DEFAULT_TASK_CALENDAR_NAME),
  # Fastmail's default tasks calendar, which can't be deleted and isn't used.
  calendars = {
    "2556ba7a-e746-46b4-aff2-afaa4e071b39" = "Calendar (iCloud)";
    "6e7ff7fd-1007-4ed2-a021-e4f50240ba10" = "Personal";
    "957c27ed-7327-4577-a4ff-01c8ee5b4892" = "Shared Parenting";
    "A1195A37-2A56-40FE-91D3-F2391C8BC081" = "DeskMinder";
    "F4EF100E-E844-11EC-8B17-2196AD52101A" = "Calendar (fastmail)";
    "a637cd5d-ddc5-4c01-9870-7960680d1cd0" = "Family";
    "eb82a51d-97af-4e62-be77-9fbdf5b907f4" = "Alberth & Llewellyn";
  };
in
{
  den.aspects.alberth.mail = {
    includes = [
      den.aspects.thunderbird
      den.aspects.thunderbird.externalGnupg
    ];

    homeManager =
      { pkgs, ... }:
      {
        accounts = {
          email.accounts.fastmail = {
            primary = true;

            # Fills in the IMAP (imap.fastmail.com:993) and SMTP
            # (smtp.fastmail.com:465) servers, with the address as the user name.
            flavor = "fastmail.com";
            address = meta.email;
            realName = meta.fullName;

            # Thunderbird has Fastmail's OAuth client built in.
            imap.authentication = "xoauth2";
            smtp.authentication = "xoauth2";

            gpg = {
              key = meta.gpgKey;
              signByDefault = true;
              encryptByDefault = false;
            };

            signature = {
              showSignature = "append";
              htmlFormat = true;
              text = ''
                <address>
                <b>Alberth Matos</b><br />
                <a href="mailto:alberth@matos.cc">alberth@matos.cc</a><br />
                <br />
                <a href="https://alberth.matos.cc">Home</a> |
                <a href="https://github.com/amatos">GitHub</a> |
                <a href="https://www.linkedin.com/in/alberthmatos">LinkedIn</a> |
                <a href="https://mstdn.social/@alberthmatos">Mastodon</a> |
                <a href="https://openpgpkey.matos.cc/.well-known/openpgpkey/matos.cc/hu/hah4j8h73y4qhdxez8g3dsj9rdibnhqi">PGP Key</a>
                </address>
              '';
            };

            thunderbird = {
              enable = true;
              settings = id: {
                "mail.server.server_${id}.storeContractID" = maildirStore;
              };
              # Home Manager sets attachPgpKey to false for accounts with a gpg
              # key; this runs after it.
              perIdentitySettings = id: {
                "mail.identity.id_${id}.attachPgpKey" = true;
              };
            };
          };

          # The Fastmail calendars in `calendars`, over CalDAV.
          calendar.accounts = lib.mapAttrs (calId: displayName: {
            remote = {
              type = "caldav";
              url = "https://caldav.fastmail.com/dav/calendars/user/${meta.email}/${calId}/";
              userName = meta.email;
            };
            thunderbird = {
              enable = true;
              settings = id: { "calendar.registry.calendar_${id}.name" = displayName; };
            };
          }) calendars;

          # Fastmail's main address book, over CardDAV.
          contact.accounts.Fastmail = {
            remote = {
              type = "carddav";
              url = "https://carddav.fastmail.com/dav/addressbooks/user/${meta.email}/Default/";
              userName = meta.email;
            };
            thunderbird.enable = true;
          };
        };

        programs.thunderbird = {
          profiles.default.settings = {
            # New accounts (including ones added by hand) default to maildir too.
            "mail.serverDefaultStoreContractID" = maildirStore;

            # No pop-up alert when new mail arrives.
            "mail.biff.show_alert" = false;
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            # Message text, read and composed. The sans-serif fallback is for
            # recipients without SF Pro.
            "font.default.x-western" = "sans-serif";
            "font.name.sans-serif.x-western" = "SF Pro Display";
            "msgcompose.font_face" = "SF Pro Display, sans-serif";
          };

          # Policies apply to the whole app (every profile).
          policies = {
            SearchEngines = {
              Add = [
                {
                  Name = "Kagi";
                  URLTemplate = "https://kagi.com/search?q={searchTerms}";
                  SuggestURLTemplate = "https://kagi.com/api/autosuggest?q={searchTerms}";
                  Method = "GET";
                  IconURL = "https://kagi.com/favicon.ico";
                  Alias = "kagi";
                }
              ];
              Default = "Kagi";
            };

            # `normal_installed` installs the add-on and keeps it from being
            # removed.
            ExtensionSettings = lib.mapAttrs (_: slug: {
              installation_mode = "normal_installed";
              install_url = "https://addons.thunderbird.net/thunderbird/downloads/latest/${slug}/latest.xpi";
            }) addons;
          };
        };
      };
  };
}
