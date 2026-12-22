# Ente Photos (museum) in a NixOS container on historian.
#
# Why a container: the Ente NixOS module always brings its own nginx for the
# web frontends (`services.ente.web.enable` is not decomposable). maitred owns
# the public edge, so that nginx must not bind the host. A private-network
# container gives it its own netns; only port 80 leaves, via forwardPorts.
#
# Public reachability is deliberate: Ente has no OIDC, and its E2EE key comes
# from the account password, so Authelia cannot sit in front of it. The mobile
# and desktop clients also call the API directly, and reverse-proxy auth would
# break them. Five vhosts are public, protected by Ente's own password +
# passkey/TOTP. That trade-off is recorded in services/default.nix.
#
# No host NAT is configured on historian (xenbr0 has its own nftables rules),
# so the container must not need outbound internet. It does not: Postgres,
# Garage and museum are all inside this netns. If a future Ente release needs
# egress (mail, push), add `networking.nat` for ve-+ rather than widening this.
#
# Port 8899 on the host is the only hole:
#   maitred Caddy -> socat (containerBridge:8899) -> 10.100.0.10:8899
#               -> containers.ente forwardPorts -> container:80 (nginx).
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.kimb.ente;

  # One name per Ente role. accounts.<domain> is the WebAuthn relying party:
  # passkeys are bound to it, so renaming it later invalidates every passkey.
  domains = {
    api = "api.kimb.dev";
    photos = "photos.kimb.dev";
    accounts = "accounts.kimb.dev";
    albums = "albums.kimb.dev";
    cast = "cast.kimb.dev";
  };

  # Everything stateful lives on the seagate, not the NVMe: the library will
  # outgrow the root filesystem by an order of magnitude.
  mediaDir = "/mnt/media-drive/ente";

  # The API front door carries big uploads. CORS headers are museum's own
  # business (it ships a cors middleware); nginx only needs the body limit and
  # must not emit a second, conflicting Access-Control-Allow-Origin.
  apiExtraConfig = ''
    client_max_body_size 50M;
  '';
in {
  options.kimb.ente.enable = lib.mkEnableOption "Ente Photos (museum + Garage S3) in a container on historian";

  config = lib.mkIf cfg.enable {
    # The bindMount parents must exist before nspawn starts, or it refuses the
    # mount. tmpfiles creates them on activation.
    systemd.tmpfiles.rules = [
      "d ${mediaDir} 0700 root root -"
      "d ${mediaDir}/state 0700 root root -"
      "d ${mediaDir}/garage 0700 root root -"
      "d ${mediaDir}/s3 0700 root root -"
    ];

    # Declaring the secrets is what makes agenix decrypt them into /run/agenix
    # at activation; the entries in secrets/secrets.nix only name recipients.
    # Without these four definitions Garage dies on a missing EnvironmentFile
    # and museum starts with no key material.
    age.secrets = {
      ente-jwt-secret.file = ../../secrets/ente-jwt-secret.age;
      ente-key-encryption.file = ../../secrets/ente-key-encryption.age;
      ente-key-hash.file = ../../secrets/ente-key-hash.age;
      garage-env.file = ../../secrets/garage-env.age;
    };

    # Restic rides this path (the seagate is historian's responsibility, a3j.4).
    # The Takeout tarballs stay under ${mediaDir}/incoming until a restore test
    # passes; that path is included too so a stray import is never only local.
    kimb.restic.extraPaths = [
      "${mediaDir}"
    ];

    containers.ente = {
      autoStart = true;
      privateNetwork = true;
      hostAddress = "192.168.130.1";
      localAddress = "192.168.130.2";

      # The only port that leaves the container. forwardPorts adds the DNAT;
      # historian's firewall already trusts the nebula interface, so maitred's
      # forwarder reaches it without another hole.
      # Five host ports, one container port. The socat generator on maitred
      # keys one forwarder per registry entry and cannot bind a port twice, so
      # each public name gets its own host port here; nginx still routes by Host.
      forwardPorts = map (p: {
        hostPort = p;
        containerPort = 80;
        protocol = "tcp";
      }) [8899 8900 8901 8902 8903];

      bindMounts = {
        # NOT /var/lib/garage or /var/lib/ente: both units declare a
        # StateDirectory, and systemd cannot set one up on a bind-mount target
        # (it fails with EBUSY, "Device or resource busy"). Garage is mounted
        # elsewhere and its config points there; museum keeps its own small
        # state inside the container on the NVMe, since the library lives in S3.
        "/data/garage" = {
          hostPath = "${mediaDir}/garage";
          isReadOnly = false;
        };
        # Generated S3 credentials, written once by the bootstrap unit below
        # and read by museum at every start. Persisted so a reboot does not
        # mint a new key pair.
        "/var/lib/ente-s3" = {
          hostPath = "${mediaDir}/s3";
          isReadOnly = false;
        };
        # agenix decrypts on the host into /run/agenix; the container has its
        # own /run, so the secrets directory must be handed in. Read-only: the
        # container never re-encrypts anything.
        "/run/agenix" = {
          hostPath = "/run/agenix";
          isReadOnly = true;
        };
      };

      config = {
        config,
        lib,
        pkgs,
        ...
      }: {
        system.stateVersion = "26.05";

        # Garage's data dirs live under a bind mount, so nothing creates them
        # for us: systemd refuses to bind-mount a missing path and garage dies
        # with "Failed to set up mount namespacing". tmpfiles runs before any
        # service, which is early enough.
        systemd.tmpfiles.rules = [
          "d /data/garage/meta 0700 garage garage -"
          "d /data/garage/data 0700 garage garage -"
        ];

        # Museum's own Postgres, over a unix socket. The module only demands a
        # password-file secret when the database is reached over TCP; a socket
        # keeps the DB off the network and the secret out of the store.
        services.ente = {
          api = {
            enable = true;
            # Creates postgres, the `ente` role and its database, and points
            # museum at /run/postgresql — a unix socket, so no password secret
            # exists or is needed.
            enableLocalDB = true;
            domain = domains.api;

            # The module's nginx integration for the API is optional and off by
            # default; the vhost below is ours so the body limit and the CORS
            # headers stay visible in one place.
            nginx.enable = false;

            settings = {
              # Garage speaks S3 path-style; are_local_buckets also disables the
              # virtual-host bucket addressing museum would otherwise assume.
              s3 = {
                are_local_buckets = true;
                garage = {
                  endpoint = "http://127.0.0.1:3900";
                  region = "garage";
                  bucket = "ente";
                  key._secret = "/var/lib/ente-s3/key";
                  secret._secret = "/var/lib/ente-s3/secret";
                };
              };

              # Session signing key. Rotating this logs every device out; it is
              # not involved in library encryption, so it can be re-keyed.
              jwt.secret._secret = "/run/agenix/ente-jwt-secret";

              # Museum's own key material (`go run tools/gen-random-keys`).
              # The defaults in local.yaml are PUBLIC example values, so they
              # must be replaced, not inherited. Losing these makes some stored
              # values unreadable: they belong in every restore, with the DB.
              key = {
                encryption._secret = "/run/agenix/ente-key-encryption";
                hash._secret = "/run/agenix/ente-key-hash";
              };
            };
          };

          web = {
            enable = true;
            inherit domains;
          };
        };

        # The module generates its vhosts with forceSSL = mkDefault true, which
        # would make nginx listen on :443 and try to obtain certificates inside
        # a network namespace with no public DNS name. Plain HTTP on :80 is the
        # contract: TLS terminates at maitred's Caddy, which preserves Host.
        services.nginx.virtualHosts = {
          ${domains.photos}.forceSSL = false;
          ${domains.albums}.forceSSL = false;
          ${domains.accounts}.forceSSL = false;
          ${domains.cast}.forceSSL = false;
        };

        # The API front door. maitred's Caddy forwards all five names here and
        # nginx routes on the Host header it was given.
        services.nginx.virtualHosts.${domains.api} = {
          forceSSL = false;
          extraConfig = apiExtraConfig;
          locations."/" = {
            proxyPass = "http://127.0.0.1:8080";
          };
        };

        # Garage: the S3 backend. Chosen over B2 so thumbnails do not cross the
        # internet on every scroll, and so the offline copy stays in restic
        # (B2) rather than becoming the only copy.
        #
        # Garage takes its cluster secrets from GARAGE_* environment variables,
        # not from the config file, which is why they arrive as an EnvironmentFile
        # (garage-env.age) instead of `_secret` paths.
        services.garage = {
          enable = true;
          # The module has no package default in this pin; name it explicitly so
          # the container closure is obvious.
          package = pkgs.garage_2;
          environmentFile = "/run/agenix/garage-env";
          settings = {
            metadata_dir = "/data/garage/meta";
            data_dir = "/data/garage/data";
            db_engine = "sqlite";

            rpc_bind_addr = "[::]:3901";
            rpc_public_addr = "127.0.0.1:3901";

            s3_api = {
              s3_region = "garage";
              api_bind_addr = "127.0.0.1:3900";
              root_domain = ".s3.kimb.dev";
            };

            admin.api_bind_addr = "127.0.0.1:3903";
          };
        };

        # Garage needs a cluster layout before it accepts buckets, and museum
        # needs a key pair before it starts. Both are imperative in garage 1.x
        # (no declarative bucket option in the NixOS module), so this oneshot
        # is the only bootstrap step. It is idempotent: an existing layout,
        # bucket, or persisted key pair is left alone.
        systemd.services.ente-s3-bootstrap = {
          description = "Create the Garage layout, bucket and key for Ente";
          wantedBy = ["multi-user.target"];
          after = ["garage.service"];
          requires = ["garage.service"];
          before = ["ente.service"];
          # The script calls garage by bare name; without this the unit's PATH
          # has no garage binary and the bootstrap dies with "command not found".
          path = [config.services.garage.package];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            # The CLI needs GARAGE_RPC_SECRET to reach the node. Only
            # garage.service gets the module's EnvironmentFile, so hand it to
            # this unit too.
            EnvironmentFile = "/run/agenix/garage-env";
          };
          script = ''
            set -eu
            mkdir -p /var/lib/ente-s3

            # One node, one zone. Assigning twice is an error; applying twice
            # is an error; both are expected on every boot after the first, so
            # both are swallowed. The bucket and key steps below are the ones
            # that must be idempotent without lying to systemd.
            node="$(garage status | grep -oE '^[0-9a-f]{16}' | head -1)"
            if [ -z "$node" ]; then
              echo "ente-s3-bootstrap: garage has no node id yet" >&2
              exit 1
            fi
            garage layout assign -z dc1 -c 100G "$node" >/dev/null 2>&1 || true
            garage layout apply --version 1 >/dev/null 2>&1 || true

            garage bucket create ente >/dev/null 2>&1 || true

            if [ ! -s /var/lib/ente-s3/key ]; then
              key="$(garage key new --name ente)"
              id="$(printf '%s\n' "$key" | sed -n 's/^Key ID: //p')"
              secret="$(printf '%s\n' "$key" | sed -n 's/^Secret key: //p')"
              printf '%s' "$id" > /var/lib/ente-s3/key
              printf '%s' "$secret" > /var/lib/ente-s3/secret
            fi

            garage bucket allow --read --write --owner ente \
              --key "$(cat /var/lib/ente-s3/key)" >/dev/null 2>&1 || true
          '';
        };

        # Museum starts as `ente`, but the bootstrap runs as root. Keep the
        # generated files readable only by that service user.
        systemd.services.ente-s3-bootstrap.postStart = ''
          chown -R ente:ente /var/lib/ente-s3
          chmod 0700 /var/lib/ente-s3
          chmod 0600 /var/lib/ente-s3/key /var/lib/ente-s3/secret
        '';
      };
    };
  };
}
