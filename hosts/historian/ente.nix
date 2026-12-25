# Ente Photos (museum) in a NixOS container on historian.
#
# Storage is Backblaze B2 directly: museum talks S3 to a dedicated bucket, and
# there is no local object store. That is the simple stack — no Garage, no
# bucket bootstrap, no bind-mount ordering. The trade-offs are written down in
# services/default.nix: first-load latency from B2, and the bucket being the
# only copy until a mirror exists.
#
# Why a container: the Ente NixOS module always brings its own nginx for the
# web frontends (`services.ente.web.enable` is not decomposable). maitred owns
# the public edge, so that nginx must not bind the host. A private-network
# container gives it its own netns; only ports 8899-8903 leave, and each maps
# to nginx on :80, which routes on the Host header.
#
# Public reachability is deliberate: Ente has no OIDC, and its E2EE key comes
# from the account password, so Authelia cannot sit in front of it. The mobile
# and desktop clients also call the API directly, and reverse-proxy auth would
# break them. The five vhosts are protected by Ente's own password + passkey.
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

  # B2 bucket for the library. Region and endpoint must match what the Backblaze
  # console shows for the bucket (e.g. us-west-004 ->
  # s3.us-west-004.backblazeb2.com). The key pair is a bucket-scoped
  # application key, never the account master key.
  b2 = {
    bucket = "kimb-ente";
    region = "us-east-005";
    endpoint = "s3.us-east-005.backblazeb2.com";
  };

  # The API front door carries uploads (photos and video), so no body limit.
  apiExtraConfig = ''
    client_max_body_size 0;
  '';
in {
  options.kimb.ente.enable = lib.mkEnableOption "Ente Photos (museum) in a container on historian, backed by B2";

  config = lib.mkIf cfg.enable {
    # Declaring the secrets is what makes agenix decrypt them into /run/agenix
    # at activation; secrets/secrets.nix only names recipients. Museum's jwt and
    # key material must be part of every restore, and so must the B2 key pair.
    # mode 0444: museum's preStart runs as the unprivileged `ente` user and
    # opens these files directly, so root-only 0400 fails with EACCES. The
    # files stay on the host in /run/agenix; readable by local users, not by
    # anything on the network.
    age.secrets = {
      ente-jwt-secret = { file = ../../secrets/ente-jwt-secret.age; mode = "0444"; };
      ente-key-encryption = { file = ../../secrets/ente-key-encryption.age; mode = "0444"; };
      ente-key-hash = { file = ../../secrets/ente-key-hash.age; mode = "0444"; };
      ente-b2-key = { file = ../../secrets/ente-b2-key.age; mode = "0444"; };
      ente-b2-secret = { file = ../../secrets/ente-b2-secret.age; mode = "0444"; };
    };

    # maitred is a router, not a personal device, so `openToPersonalDevices`
    # does not cover its forwarders. Open exactly the five ports nginx binds,
    # nothing else: knit-web (8088) and dsh (3099) needed the same treatment.
    kimb.nebula.extraInboundRules = map (p: {
      port = p;
      proto = "tcp";
      host = "any";
    }) [8899 8900 8901 8902 8903];

    containers.ente = {
      autoStart = true;
      # Host networking, the same shape as the knit-web container on this box:
      # no private netns, no nspawn port proxy, no host NAT. The private-network
      # variant handed the container a random /28 instead of the configured
      # localAddress, so maitred's forwarders dialled a dead address. nginx now
      # binds dedicated host ports and museum uses a private one.
      privateNetwork = false;

      bindMounts = {
        # agenix decrypts on the host into /run/agenix; the container has its
        # own /run, so hand the directory in read-only.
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

        # Museum plus its own Postgres over a unix socket. A socket keeps the
        # DB off the network and avoids a password secret entirely.
        services.ente = {
          api = {
            enable = true;
            # Creates postgres, the `ente` role and database, and points museum
            # at /run/postgresql.
            enableLocalDB = true;
            domain = domains.api;
            nginx.enable = false;

            settings = {
              # Direct B2: not a "local bucket", so museum uses virtual-hosted
              # addressing rather than path style.
              s3 = {
                # Default is true, which is MinIO's path-style local-bucket mode.
                # Against a real S3 provider museum must use virtual-hosted
                # addressing; leaving this at the default makes /files/upload-url
                # fail with a 500 while everything else looks healthy.
                are_local_buckets = false;

                # The key name is not decorative: museum maps these onto its
                # storage classes (b2-eu-cen = primary hot, wasabi-... =
                # secondary, scw-... = cold). An unknown name is ignored, and the
                # S3 client is then built with no region.
                b2-eu-cen = {
                  endpoint = b2.endpoint;
                  region = b2.region;
                  bucket = b2.bucket;
                  key._secret = "/run/agenix/ente-b2-key";
                  secret._secret = "/run/agenix/ente-b2-secret";
                };
              };

              # 8080 is taken on the host (and host networking means the
              # container shares it); nginx proxies the api vhost here.
              http.port = 18080;

              # Session signing key. Rotating it logs every device out.
              jwt.secret._secret = "/run/agenix/ente-jwt-secret";

              # Museum's own key material. local.yaml ships PUBLIC example
              # values; these replace them and belong in every restore.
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

        # The module generates its vhosts with forceSSL = mkDefault true and a
        # single listener. Override both: TLS terminates at maitred's Caddy
        # (which preserves Host), and maitred forwards each public name to its
        # own port because the socat generator cannot bind one port twice. Every
        # vhost therefore listens on all five ports and routes on Host.
        services.nginx.virtualHosts =
          lib.genAttrs
          [domains.photos domains.albums domains.accounts domains.cast]
          (name: {
            forceSSL = false;
            listen = map (p: {
              addr = "0.0.0.0";
              port = p;
              ssl = false;
            }) [8899 8900 8901 8902 8903];
          })
          // {
            ${domains.api} = {
              forceSSL = false;
              listen = map (p: {
                addr = "0.0.0.0";
                port = p;
                ssl = false;
              }) [8899 8900 8901 8902 8903];
              extraConfig = apiExtraConfig;
              locations."/" = {
                proxyPass = "http://127.0.0.1:18080";
              };
            };
          };
      };
    };
  };
}
