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
    age.secrets = {
      ente-jwt-secret.file = ../../secrets/ente-jwt-secret.age;
      ente-key-encryption.file = ../../secrets/ente-key-encryption.age;
      ente-key-hash.file = ../../secrets/ente-key-hash.age;
      ente-b2-key.file = ../../secrets/ente-b2-key.age;
      ente-b2-secret.file = ../../secrets/ente-b2-secret.age;
    };

    containers.ente = {
      autoStart = true;
      privateNetwork = true;
      hostAddress = "192.168.130.1";
      localAddress = "192.168.130.2";

      # One host port per public name: maitred's socat generator keys one
      # forwarder per registry entry and cannot bind a port twice. All five
      # land on nginx :80, which routes by Host.
      forwardPorts = map (p: {
        hostPort = p;
        containerPort = 80;
        protocol = "tcp";
      }) [8899 8900 8901 8902 8903];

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
              s3.b2-ente = {
                endpoint = b2.endpoint;
                region = b2.region;
                bucket = b2.bucket;
                key._secret = "/run/agenix/ente-b2-key";
                secret._secret = "/run/agenix/ente-b2-secret";
              };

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

        # The module generates its vhosts with forceSSL = mkDefault true, which
        # would make nginx listen on :443 and request certificates inside a
        # namespace with no public name. Plain HTTP on :80 is the contract: TLS
        # terminates at maitred's Caddy, which preserves Host.
        services.nginx.virtualHosts = {
          ${domains.photos}.forceSSL = false;
          ${domains.albums}.forceSSL = false;
          ${domains.accounts}.forceSSL = false;
          ${domains.cast}.forceSSL = false;
        };

        # The API front door. maitred forwards all five names here and nginx
        # routes on the Host header it was given.
        services.nginx.virtualHosts.${domains.api} = {
          forceSSL = false;
          extraConfig = apiExtraConfig;
          locations."/" = {
            proxyPass = "http://127.0.0.1:8080";
          };
        };
      };
    };
  };
}
