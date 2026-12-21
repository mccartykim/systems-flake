# Centralized service configuration for kimb.dev infrastructure
# Auto-injected via commonModules — each host picks up its services
# based on config.networking.hostName, so no per-host wiring is needed.
{config, ...}: let
  hostServices = {
    # Rich Evans services
    rich-evans = {
      # DISABLED 2026-10-10 with the lifecoach stack (moving soon; buttons
      # going in a box). Flipping to false drops the coach.kimb.dev vhost +
      # maitred's socat forwarder, following the buildbot pattern: entry
      # kept so the DNS record isn't pointing at a vhost that exists.
      life-coach-dashboard = {
        enable = false;
        # lifecoach-organism dashboard runs on 8586; the old
        # org-life-coach dashboard on 8585 is now mkForce-disabled.
        port = 8586;
        subdomain = "coach";
        host = "rich-evans";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
    };

    # Historian services (the beefy always-on Beelink)
    historian = {
      # Knitwork webApp SPA — the KMP wasmJs bundle, built at container start
      # inside a nixos-container (see hosts/historian/knitwork-web.nix) on this
      # box, offloading the build from rich-evans/the router. publicAccess=
      # false: no auto-vhost — the hand-written knit.kimb.dev vhost in
      # reverse-proxy.nix reverse_proxies via maitred's socat forwarder to this
      # host's Nebula IP:8088.
      knit-web = {
        enable = true;
        port = 8088;
        subdomain = "knit-web";
        host = "historian";
        auth = "none";
        publicAccess = false;
        websockets = false;
      };

      # === a3j.5 low-risk migrations (from rich-evans) — placeholders OFF
      # until each cutover push flips enable here and removes the entry
      # from the rich-evans bucket below. The host files
      # (hosts/historian/{borges,knitwork,knitwork-bff,homepage}.nix) are
      # mkIf-gated on these, so they are inert while enable=false. maitred's
      # duplicate entries (maitred bucket below) keep pointing at rich-evans
      # until each cutover flips their `host` to historian — that repoints
      # the socat forwarders + vhosts. ===

      borges = {
        # Disabled 2026-12-21: the ebook library lived on a lost drive and
        # /mnt/media-drive/borges/lib is gone. borges fails at start and takes
        # historian activation down with exit code 4. Restore the data, then
        # flip this back on.
        enable = false;
        port = 7171;
        subdomain = "borges";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      knit = {
        enable = true;
        port = 8080;
        subdomain = "knit";
        host = "historian";
        auth = "none";
        publicAccess = true;
        # The lexicon host / AppView is plain HTTP; the firehose indexer's
        # WebSocket is an *outbound* wss to the relay, so no inbound websockets.
        websockets = false;
      };
      knit-bff = {
        enable = true;
        port = 8787;
        subdomain = "knit-bff";
        host = "historian";
        auth = "none";
        # No subdomain of its own — reached via /api/* on knit.kimb.dev
        # (publicAccess=false drives only maitred's socat forwarder).
        publicAccess = false;
        websockets = false;
      };
      homepage = {
        enable = true;
        port = 8082;
        subdomain = "home-rich";
        host = "historian";
        auth = "none";
        publicAccess = false;
        websockets = false;
      };
      # Home Assistant — the a3j.6 phase-6a migration from rich-evans (with
      # mosquitto; see hosts/historian/home-assistant.nix). auth="builtin":
      # HA does its own login; maitred's socat forwarder bridges hass.kimb.dev
      # to this host's Nebula IP (registry-driven repoint).
      homeassistant = {
        enable = true;
        port = 8123;
        subdomain = "hass";
        host = "historian";
        auth = "builtin";
        publicAccess = true;
        websockets = true;
      };
      # Copyparty — the a3j.6 phase-6b migration from rich-evans (with the
      # seagate local since a3j.4; see hosts/historian/copyparty.nix).
      #
      # DISABLED 2026-10-28 per Kimb: never actually used. The entry was
      # always documented as aspirational (files.kimb.dev never had a maitred
      # duplicate, so it was reached by IP:3923 only), but historian's own
      # edge generates a vhost for every publicAccess service in its bucket,
      # so this entry was making that Caddy attempt — and fail — an ACME
      # issuance for a name with no service behind it. Disabling it stops the
      # service, drops the maitred socat forwarder, and removes the vhost.
      # State at /mnt/media-drive/copyparty and /var/lib/copyparty is
      # untouched; re-enable by flipping enable back to true.
      copyparty = {
        # Disabled 2026-11-06: the flake's overlay build for this package fails
        # on the current nixpkgs pin ("makeWrapper doesn't understand the arg
        # --prefix PATH : …", from its re-wrapped python3 + partftpy). Re-enable
        # once that is resolved; see hosts/historian/configuration.nix.
        enable = false;
        port = 3923;
        subdomain = "files";
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      # Grafana + Prometheus — the a3j.8.1 migration from maitred (see
      # hosts/historian/monitoring.nix). Grafana keeps its conventional 3000.
      # (forgejo, which had moved to 3030 in that same push, was disabled
      # 2026-09-23 with the bridge crew.) The maitred-bucket duplicates below
      # keep driving the
      # grafana/prometheus vhosts, authelia rules, and socat forwarders on
      # the router (reverse = flip host back + re-enable in maitred's
      # monitoring.nix).
      grafana = {
        enable = true;
        port = 3000;
        subdomain = "grafana";
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      prometheus = {
        enable = true;
        port = 9090;
        subdomain = "prometheus";
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      # === a3j.8.2: the public edge (from maitred). These activate historian's
      # reverse-proxy.nix / authelia.nix / blog-service.nix / dns-update.nix.
      # MAITRED'S BUCKET IS UNTOUCHED during (a): maitred keeps owning the
      # public edge + its DNS/proxy/DNAT until the (b) flip. ===
      authelia = {
        enable = true;
        port = 9091;
        subdomain = "auth";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      reverse-proxy = {
        enable = true;
        port = 80;
        subdomain = "www";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      blog = {
        enable = true;
        port = 8080;
        subdomain = "blog";
        host = "historian";
        containerIP = "192.168.102.3";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      # keyed james bible — keys a question into a span of KJV verses using Jev,
      # then clips the passage from a local KJV corpus
      # (hosts/historian/kjv.nix). Port 8765 is the app's own default, pinned
      # here so the Caddy vhost and the unit cannot drift apart.
      #
      # auth = "none": no Authelia gate, so the page is public like borges.
      # Abuse, not access, is the risk: every distinct question bills an
      # OpenRouter call (~$0.00017), so the app enforces its own per-client and
      # global token buckets and answers 429 with Retry-After. The real backstop
      # is a spend limit on the OpenRouter key.
      #
      # There is a duplicate of this entry under the maitred bucket: maitred is
      # still the public edge for kimb.dev, so it needs one to generate the
      # kjv.kimb.dev vhost and its socat forwarder to this host.
      kjv = {
        enable = true;
        port = 8765;
        subdomain = "kjv";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      # Plaid Link callback — the public HTTPS name for the money_checker
      # workspace's link server. Plaid production OAuth (Chase and others)
      # requires a registered HTTPS redirect URI, so the link flow needs a
      # stable public name. The registered URI is
      # https://plaid.kimb.dev/callback.
      #
      # The link server is NOT a NixOS service. The money_checker workspace
      # starts it for one link session and stops it after; this entry only
      # publishes the name. The server must listen on 0.0.0.0:8766 while a
      # session is open, not on 127.0.0.1: maitred terminates TLS and connects
      # to historian's Nebula address, so a loopback-only bind leaves that
      # address unanswered and the forwarder fails. With no server running, the
      # vhost answers 502.
      #
      # Port 8766: 8765 belongs to the keyed-james-bible app (kjv.nix).
      #
      # auth = "none" is deliberate. The OAuth redirect returns the browser to
      # /callback, and an Authelia login bounce on that path breaks the flow.
      # The link server's one-time session cookie is the gate. Caddy in nixpkgs
      # has no rate-limit plugin, so the server must rate-limit itself.
      #
      # There is a duplicate of this entry under the maitred bucket: maitred is
      # still the public edge for kimb.dev, so it needs one to generate the
      # plaid.kimb.dev vhost and its socat forwarder to this host. After the
      # a3j.8.2 edge flip, historian's own Caddy serves this vhost at
      # 127.0.0.1:8766 and the maitred duplicate goes away.
      plaid-link = {
        enable = true;
        port = 8766;
        subdomain = "plaid";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
    };

    # Maitred services (router + reverse proxy)
    maitred = {
      authelia = {
        enable = true;
        port = 9091;
        subdomain = "auth";
        host = "maitred";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      grafana = {
        enable = true;
        port = 3000;
        subdomain = "grafana";
        # a3j.8.1: the SERVICE moved to historian; this maitred duplicate
        # (enable=true, host=historian) keeps driving the Caddy vhost,
        # authelia one-factor rule, DNS local-data, and the socat forwarder
        # (LAN:3000 -> historian Nebula :3000). The monitoring units
        # themselves are gated on host == "maitred" in monitoring.nix.
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      prometheus = {
        enable = true;
        port = 9090;
        subdomain = "prometheus";
        # a3j.8.1: service moved to historian — same duplicate/forwarder
        # pattern as grafana above.
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      homepage = {
        enable = true;
        port = 8082;
        subdomain = "home";
        host = "maitred";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      blog = {
        enable = true;
        port = 8080;
        subdomain = "blog";
        host = "maitred";
        containerIP = "192.168.100.3";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      knit = {
        enable = true;
        port = 8080;
        subdomain = "knit";
        host = "historian";
        auth = "none";
        publicAccess = true;
        # No containerIP: knit runs as a host service on historian (a3j.5;
        # the entry under the historian bucket above), not as a maitred
        # container. This entry exists only so maitred's reverse-proxy
        # generates the knit.kimb.dev vhost and the socat forwarder
        # (containerBridge:8080 → historian Nebula 10.100.0.10:8080) engages
        # via the `host != "maitred"` filter.
        websockets = false;
      };
      # Knitwork BFF — the ATProto OAuth write relay, now on historian (a3j.5;
      # hosts/historian/knitwork-bff.nix). publicAccess=false so this drives
      # ONLY the socat forwarder (containerBridge:8787 → historian Nebula
      # 10.100.0.10:8787), NOT a vhost: the BFF is reached via /api/* on
      # the hand-written knit.kimb.dev vhost in reverse-proxy.nix, not its own
      # subdomain. Mirrors how the `knit` entry above works, minus the vhost.
      knit-bff = {
        enable = true;
        port = 8787;
        subdomain = "knit-bff";
        host = "historian";
        auth = "none";
        publicAccess = false;
        websockets = false;
      };
      # Knitwork webApp SPA — the KMP wasmJs bundle, built at container start
      # inside a nixos-container on historian (see hosts/historian/knitwork-
      # web.nix; the real entry is under the historian bucket above). This
      # duplicate exists only to drive maitred's socat forwarder
      # (containerBridge:8088 → historian Nebula 10.100.0.10:8088) via the
      # `host != "maitred"` filter and feed the port to the hand-written
      # knit.kimb.dev vhost. No containerIP (remote host) → the vhost reverse-
      # proxies to containerBridge, where the socat forwarder listens.
      knit-web = {
        enable = true;
        port = 8088;
        subdomain = "knit-web";
        host = "historian";
        auth = "none";
        publicAccess = false;
        websockets = false;
      };
      # DeepSeek Harness Web UI — the agent's browser front end, a host service
      # on historian (hosts/historian/dsh.nix; the real entry lives there as
      # `kimb.dsh.enable`). This duplicate drives, in one entry: the
      # dsh.kimb.dev vhost on maitred's Caddy, the `dsh-proxy` socat forwarder
      # (containerBridge:3099 → historian Nebula 10.100.0.10:3099), the unbound
      # split-horizon record, and the Authelia two_factor access rule.
      #
      # auth = "authelia" is deliberate and should not be relaxed: this is an
      # agent with a shell running as kimb, so the public edge must be SSO-gated.
      # dsh also enforces its own Host fence; `--trusted-host dsh.kimb.dev` in
      # dsh.nix is what keeps the proxied authority from being 403'd on /api.
      dsh = {
        enable = true;
        port = 3099;
        subdomain = "dsh";
        host = "historian";
        auth = "authelia";
        publicAccess = true;
        websockets = true;
        # The 401 from dsh's root page goes here, where the dsh-pair plugin
        # trades the Remote-User header Authelia forwarded for dsh's own
        # launch-token exchange. The token still gates the direct overlay URL.
        pairPath = "/pair";
      };
      # Plaid Link callback — the money_checker link server on historian. This
      # duplicate drives, in one entry: the plaid.kimb.dev vhost on maitred's
      # Caddy, the `plaid-link-proxy` socat forwarder (containerBridge:8766 →
      # historian Nebula 10.100.0.10:8766), and the unbound split-horizon
      # record. auth = "none" means no Authelia rule: the OAuth redirect must
      # land on the link server without an SSO bounce. See the historian-bucket
      # entry for the full reasoning.
      plaid-link = {
        enable = true;
        port = 8766;
        subdomain = "plaid";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      reverse-proxy = {
        enable = true;
        port = 80;
        subdomain = "www";
        host = "maitred";
        containerIP = "192.168.100.2";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      # These services run on remote hosts but are proxied through maitred
      homeassistant = {
        enable = true;
        port = 8123;
        subdomain = "hass";
        host = "historian";
        auth = "builtin";
        publicAccess = true;
        websockets = true;
      };
      matrix = {
        enable = true;
        port = 6167;
        subdomain = "matrix";
        host = "historian"; # a3j.6: Tuwunel moved from rich-evans (hosts/historian/matrix.nix)
        auth = "builtin";
        publicAccess = true;
        websockets = true;
      };
      jellyfin = {
        enable = true;
        port = 8096;
        subdomain = "media";
        host = "historian";
        auth = "builtin";
        publicAccess = true;
        websockets = true;
      };
      # buildbot master+worker disabled 2026-06-22 (abandoned the buildbot-nix
      # effort vs private-repo flake inputs). Entry kept disabled so the
      # buildbot.kimb.dev DNS record + Caddy vhost stop pointing at nothing.
      buildbot = {
        enable = false;
        port = 80;
        subdomain = "buildbot";
        host = "rich-evans";
        auth = "none";
        publicAccess = true;
        websockets = true;
      };
      # DISABLED 2026-10-10 with the lifecoach stack (see the rich-evans
      # bucket above). This maitred-bucket duplicate drove only the socat
      # forwarder + authelia rule for coach.kimb.dev; both stop here.
      life-coach-dashboard = {
        enable = false;
        # lifecoach-organism dashboard runs on 8586; the old
        # org-life-coach dashboard on 8585 is now mkForce-disabled.
        port = 8586;
        subdomain = "coach";
        host = "rich-evans";
        auth = "authelia";
        publicAccess = true;
        websockets = false;
      };
      # Borges — EPUB-first ebook server, running on historian (a3j.5; the entry under the
      # historian bucket above). No containerIP:
      # borges runs as a host service on historian, not as a maitred
      # container. This entry exists only so
      # maitred's reverse-proxy generates the borges.kimb.dev vhost and the
      # socat forwarder (containerBridge:7171 -> rich-evans Nebula
      # 10.100.0.40:7171) engages via the `host != "maitred"` filter.
      # auth = "none": borges does its own HTTP Basic + session auth; an
      # Authelia gate would break the e-reader clients (KOReader/CrossPoint
      # speak Basic + x-auth-user, not an interactive SSO flow).
      borges = {
        # Disabled 2026-12-21: the ebook library lived on a lost drive and
        # /mnt/media-drive/borges/lib is gone. borges fails at start and takes
        # historian activation down with exit code 4. Restore the data, then
        # flip this back on.
        enable = false;
        port = 7171;
        subdomain = "borges";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      # keyed james bible — runs as a host service on historian (the entry under
      # the historian bucket above). No containerIP: this duplicate exists only
      # so maitred's reverse-proxy.nix generates the kjv.kimb.dev vhost and the
      # socat forwarder (containerBridge:8765 -> historian Nebula :8765)
      # engages via the `host != "maitred"` filter. Without it the record
      # resolves to maitred and the connection is refused, because maitred is
      # still the public edge for this domain.
      kjv = {
        enable = true;
        port = 8765;
        subdomain = "kjv";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      # ===== ENTE PHOTOS (container on historian, hosts/historian/ente.nix) =====
      # Five names, one backend. Ente's module serves all of them from one nginx
      # inside the container, routed by Host, so each entry needs its own host
      # port only because the socat generator keys a forwarder per entry and two
      # socat units cannot bind the same port. The container forwards 8899-8903
      # to its port 80; maitred's Caddy targets the matching bridge port.
      #
      # auth = "none" is deliberate: Ente has no OIDC, its native clients call
      # the API directly, and its library key comes from the account password.
      # Authelia in front would break the apps and add nothing. The five hosts
      # are public by design, protected by Ente's password + passkey.
      # accounts.<domain> is the WebAuthn relying party; renaming it invalidates
      # every passkey, so these names are permanent.
      ente-api = {
        enable = true;
        port = 8899;
        subdomain = "api";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      ente-photos = {
        enable = true;
        port = 8900;
        subdomain = "photos";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      ente-accounts = {
        enable = true;
        port = 8901;
        subdomain = "accounts";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      ente-albums = {
        enable = true;
        port = 8902;
        subdomain = "albums";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
      ente-cast = {
        enable = true;
        port = 8903;
        subdomain = "cast";
        host = "historian";
        auth = "none";
        publicAccess = true;
        websockets = false;
      };
    };
  };
in {
  kimb.services = hostServices.${config.networking.hostName} or {};
}
