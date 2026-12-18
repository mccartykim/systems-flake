# DeepSeek Harness (dsh) as an always-on Web service on historian.
#
# Binds historian's Nebula address so other overlay hosts can reach the Web UI,
# and nothing else: dsh's `--host` takes one concrete local address and rejects
# wildcards, because binding every interface would expose the agent's shell
# execution to the whole network.
#
# == Two ways in: https://dsh.kimb.dev, and the overlay URL as break-glass ==
#
# The canonical route is https://dsh.kimb.dev, published through maitred's Caddy
# edge with Authelia in front. That is driven entirely by the `dsh` entry in the
# maitred bucket of services/default.nix: one entry yields the Caddy vhost, the
# `dsh-proxy` socat forwarder to this host, the unbound split-horizon record,
# and the Authelia two_factor rule. Two flags here make it work, neither
# optional:
#
#   --public-url    so the token URL printed to the journal (and DSH_WEB_URL)
#                   names the address a browser can actually open. It grants
#                   no trust by itself.
#   --trusted-host  dsh's /api fence is a DNS-rebinding defense keyed on the
#                   Host header. Caddy preserves Host, so the proxied authority
#                   must be allowlisted or every /api call answers 403 while the
#                   index page still loads — which reads like a cookie bug.
#                   Verified: without it Host=dsh.kimb.dev gets 403, with it 401.
#
# == Pairing: /pair turns the Authelia identity into dsh's own cookie ==
#
# Authelia answers "who are you"; dsh still answers "is this browser paired with
# this process", because its session cookie is signed with a secret in
# ~/.dsh/.credentials.yaml that Authelia cannot mint. Without a cookie the root
# page is a plain 401 that tells the reader to reopen the URL dsh printed — the
# message that sent a phone to an SSH session just to copy a token.
#
# The dsh-pair plugin (./dsh-pair.mjs) closes that gap. It registers GET /pair,
# which redirects to ctx.connection.authenticatedUrl() — the same token URL the
# journal prints. Caddy's generated dsh vhost sends a 401 from "/" there, so the
# browser that just passed Authelia pairs itself and lands back on the app.
#
# /pair trusts the Remote-User header only from the declared reverse-proxy peer
# (below). This is not a statement about the browser's network: the phone can be
# on LTE, and Authelia can be opened from any machine, because Caddy always
# dials dsh from its own address. The check exists because historian keeps
# `openToPersonalDevices = true`, so other overlay peers can reach 3099 and
# could otherwise send Remote-User themselves. Direct overlay access still
# demands the launch token, which keeps the break-glass path intact. When the
# edge moves to historian and this listener binds loopback, the check can become
# loopback-only or be deleted.
#
# The direct overlay URL (http://10.100.0.10:3099/, token URL in the journal
# with --public-url removed) remains the break-glass path if Caddy or Authelia
# is down; the bind address stays on the Nebula IP rather than loopback because
# maitred's socat forwarder targets 10.100.0.10:3099.
#
# a3j.8.2 note: when the public edge flips to historian's own Caddy, that
# generated vhost targets 127.0.0.1 (see reverse-proxy.nix), so the flip must
# either bind dsh to loopback here or special-case the target — otherwise the
# vhost 502s. Add the `dsh` entry to the historian bucket in the same change,
# with `pairPath = "/pair"` so the pairing route survives the move.
#
# == Why the route is ollama.com and not the local ollama ==
#
# The obvious wiring points dsh at historian's own ollama (127.0.0.1:11434),
# which does proxy cloud models server-side. That works, but it makes this
# service depend on ollama's imperative sign-in state in ~/.ollama/config.json:
# when that session expires dsh still starts and still lists models, and every
# request then fails at the provider with nothing in this flake able to repair
# it. Talking to ollama.com directly removes that second dependency. Both
# transports were measured to return correct tool calls.
#
# The credential stays in ~/.dsh/.credentials.yaml (the stored credential file,
# which outranks the environment) because DSH_HOME must remain the default for
# the service to find it. That file is host state, not flake state: recreating
# this host needs it restored, or the service fails loud with MISSING_CREDENTIAL.
#
# Nothing here hardcodes a model catalogue beyond the entries below; adding one
# is a rebuild, not a config edit, and that is deliberate for an always-on box.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.kimb.dsh;
  dshHome = "/home/kimb/.dsh";
  registry = import ../nebula-registry.nix;

  # The peers Caddy may dial from. maitred owns the public edge today; the
  # loopback entries are for the a3j.8.2 flip, when the vhost targets
  # 127.0.0.1 and this listener binds loopback. Listing them now means the
  # flip does not also have to edit the pairing trust list.
  pairProxies = [registry.nodes.maitred.ip "127.0.0.1" "::1"];
in {
  options.kimb.dsh.enable = lib.mkEnableOption "the DeepSeek Harness Web UI as a host service";

  config = {
    # The provider patch. dsh reads providers from a Cordis patch overlay, and a
    # `--patch` overlay is applied after the profile layer, so this arrives from
    # the Nix store without dsh ever writing to it.
    #
    # `apiKeyEnv` names the credential reference only; the value lives in dsh's
    # stored credential file. ollama.com needs a real key, so unlike a local-ollama
    # route this one cannot use a placeholder header.
    environment.etc."dsh/ollama.cordis.yml".text = ''
      - id: llm-pi-ai
        config:
          providers:
            ollama:
              displayName: Ollama Cloud
              apiKeyEnv: OLLAMA_LAUNCH_DSH_API_KEY
              api: openai-completions
              baseURL: https://ollama.com/v1
              models:
                # Ollama reports deepseek-v4.1-flash as vision-capable (its
                # /api/show lists "vision"), and dsh gates image input on this
                # declared list rather than probing the provider. Listing image
                # is what lets the composer send an attached image.
                - id: deepseek-v4.1-flash
                  name: deepseek-v4.1-flash
                  contextWindow: 1048576
                  maxTokens: 393216
                  input: [text, image]
                  # Ollama's OpenAI-compatible endpoint takes reasoning_effort
                  # low/high/max, which are the levels its /api/show reports for
                  # this model. No `off` row on purpose: dsh wires a chosen "off"
                  # by omitting reasoning_effort, so declaring off would also
                  # switch the unpicked default to silence that parameter; left
                  # out, an unpicked level keeps Ollama's own default (high).
                  reasoningEfforts:
                    low: low
                    high: high
                    max: max
                - id: kimi-k3
                  name: kimi-k3
                  contextWindow: 1048576
                  maxTokens: 1048576
                  input: [text, image]
                - id: glm-5.3
                  name: glm-5.3
                  contextWindow: 1048576
                  maxTokens: 1048576
                  input: [text]

            # Google's Gemini API. pi-ai ships this route and its model
            # catalog (23 models), so only the credential reference is
            # declared here: api, baseURL, and the model list come from the
            # installed catalog. GEMINI_API_KEY is the provider's own ambient
            # default; apiKeyEnv names the reference the stored credential
            # file actually holds, so the two must stay in step with
            # ~/.dsh/.credentials.yaml.
            google:
              displayName: Google
              apiKeyEnv: GOOGLE_API_KEY

            # OpenRouter's aggregated catalog (396 chat models in the
            # installed pi-ai data). Same rule: only the credential reference
            # is declared. OpenRouter personalizes the list per key by calling
            # /models/user on first use, so the selector shows the models this
            # key can actually reach.
            openrouter:
              displayName: OpenRouter
              apiKeyEnv: OPENROUTER_API_KEY

      - id: agent-default-model
        config:
          provider: ollama
          model: deepseek-v4.1-flash

      - id: web-search-deepseek
        config:
          baseURL: https://ollama.com/v1
          model: deepseek-v4.1-flash
          apiKeyEnv: OLLAMA_LAUNCH_DSH_API_KEY
    '';

    # The pairing route. The loader patch inserts one Host row; the row names
    # the plugin by absolute path, which the Loader converts to a file URL
    # anchored beside this patch. Keeping both files under /etc means the row
    # arrives from the Nix store with the rest of the service config and the
    # real profile under ~/.dsh is never edited.
    environment.etc."dsh/pair/pair.mjs".source = ./dsh-pair.mjs;
    environment.etc."dsh/pair/pair.cordis.yml".text = ''
      - insert:
          - id: kimb-dsh-pair
            name: /etc/dsh/pair/pair.mjs
            config:
              trustedProxies: ${builtins.toJSON pairProxies}
    '';

    # Runs as a system unit rather than a user unit: a user unit would need
    # lingering enabled and would not be described by this flake. User is kimb so
    # the agent's tool calls run as the human, which is what the credential file
    # and the workspace permissions already assume.
    systemd.services.dsh = lib.mkIf cfg.enable {
      description = "DeepSeek Harness Web UI";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target"];
      wants = ["network-online.target"];

      # Restart on any exit: this is a long-lived server a person connects to, so
      # a crash should cost one restart, not a silent outage until someone notices.
      startLimitIntervalSec = 0;

      # The bash tool spawns the bare name `bash` (dsh-bash-local builds
      # `['bash', '-c', command]`), and dsh-subprocess-local resolves it against
      # the child PATH, which it derives from this process's environment. The
      # dsh wrapper alone contributes only pnpm, so without this every
      # model-initiated shell call fails with `command "bash" was not found on
      # PATH` and the harness cannot run a single command.
      #
      # This must be a real toolbelt, not just a shell: this is a coding
      # harness, so git/rg/python/node are part of the contract. `path` is a
      # service-level option that systemd turns into PATH, so it belongs here
      # and not inside serviceConfig (where a `path` key is the unrelated
      # systemd Path= filesystem directive).
      #
      # systemd-run lets dsh-subprocess-local reach its linux-scope
      # containment, and bubblewrap is the sandbox chain's first rung. The
      # chain is bwrap then Landlock; the Landlock launcher (landlock-run) is
      # absent from the nixpkgs build, so bwrap is the only usable backend
      # here. That matters because the sandbox fails closed: with no backend,
      # every command returns SANDBOX_UNAVAILABLE rather than running
      # unconfined. `workspace-write` then gives a read-only host root, a
      # private PID namespace, an ephemeral /tmp, and writable binds for the
      # workspace only.
      #
      # linux-scope additionally needs `systemd-run --user` plus
      # XDG_RUNTIME_DIR from a systemd *user* manager, which a system unit
      # cannot provide; it falls back to plain spawn. The sandbox is a
      # separate mechanism and still applies.
      path = [
        pkgs.bashInteractive
        pkgs.bubblewrap
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.gnused
        pkgs.findutils
        pkgs.systemd
        pkgs.git
        pkgs.ripgrep
        pkgs.jq
        pkgs.python3
        pkgs.nodejs_24
        # The host's own profiles, so tools installed outside this list (the
        # user's home-manager profile, system packages) resolve as they do for
        # an interactive login. Last, so the pinned shell above wins a clash.
        # These are named by their prefix: `path` appends /bin and /sbin, so
        # spelling out "/run/current-system/sw/bin" would yield ".../bin/bin".
        "/run/current-system/sw"
        "/etc/profiles/per-user/kimb"
      ];

      serviceConfig = {
        Type = "simple";
        User = "kimb";
        Group = "users";
        Restart = "always";
        RestartSec = 5;

        # The bash tool spawns the bare name `bash` (dsh-bash-local builds
        # `['bash', '-c', command]`), and dsh-subprocess-local resolves it against
        # the child PATH, which it derives from this process's environment. The
        # wrapper alone contributes only pnpm, so without this every
        # model-initiated shell call fails with `command "bash" was not found on
        # PATH` — the harness cannot run a single command.
        #
        # This must be a real toolbelt, not just a shell: this is a coding
        # harness, so git/rg/python/node are part of the contract. The listed
        # entries guarantee the shell and coreutils exist regardless of how the
        # system profile is shaped.
        #
        # systemd-run is included so dsh-subprocess-local can reach its
        # linux-scope containment. That path needs `systemd-run --user` plus
        # XDG_RUNTIME_DIR from a systemd *user* manager; a system unit has
        # neither, so it degrades to unconfined spawn with a logged warning.
        # A lingering-enabled user unit is the way to get real containment.

        # Also expose the host's own profiles, so tools installed outside this
        # list (the user's home-manager profile, system packages) resolve the
        # same way they do for an interactive login. Kept after `path` so the
        # pinned shell above always wins any collision.
        # DSH_HOME stays at its default so the stored credential file is found.
        # HOME is set explicitly because a system unit does not inherit one, and
        # dsh resolves several paths from it.
        Environment = [
          "HOME=/home/kimb"
          "DSH_HOME=${dshHome}"
        ];

        ExecStart = lib.concatStringsSep " " [
          "${pkgs.dsh}/bin/dsh"
          "--profile web"
          "--patch /etc/dsh/ollama.cordis.yml"
          "--patch /etc/dsh/pair/pair.cordis.yml"
          "--no-open"
          "--host 10.100.0.10"
          "--port 3099"
          # Advertised root (journal token URL, DSH_WEB_URL) — grants no trust.
          "--public-url https://dsh.kimb.dev"
          # Admit the authority Caddy forwards (Host is preserved). Variadic, so
          # it must stay last: everything after it is another authority.
          "--trusted-host dsh.kimb.dev"
        ];

        # The agent executes commands and writes files under the workspace it is
        # pointed at, so give it a normal writable environment rather than the
        # store: PrivateTmp is off because a temp dir that vanishes mid-session
        # breaks long tool calls.
        WorkingDirectory = "/home/kimb";
      };
    };

    # dsh's `--host` is a concrete address, so the port is opened only on the
    # overlay interface. historian sets `openToPersonalDevices = true`, which
    # already trusts every port from desktops/laptops/mobile; this rule keeps the
    # service reachable from servers too and, more importantly, states the
    # dependency instead of relying on that blanket trust.
    kimb.nebula.extraInboundRules = lib.mkIf cfg.enable [
      {
        port = 3099;
        proto = "tcp";
        group = "servers";
      }
      # maitred's `dsh-proxy` socat forwarder is the hop that makes
      # https://dsh.kimb.dev reachable: it dials 10.100.0.10:3099 from maitred.
      # maitred is group "routers", not "servers" and not a personal-device
      # group, so without this rule the forwarder connects into a silent drop
      # (verified: maitred reaches historian's 7171/8765/8096, not 3099).
      {
        port = 3099;
        proto = "tcp";
        host = "maitred";
      }
    ];
  };
}
