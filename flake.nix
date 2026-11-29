{
  description = "Kimb's system flakes";

  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Add flake-parts
    flake-parts.url = "github:hercules-ci/flake-parts";

    # Nil lsp thingy
    nil-flake.url = "github:oxalica/nil";

    # Home manager
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Darwin (cronut, x86_64) stays on the 26.05 toolchain: nixpkgs 26.11
    # dropped x86_64-darwin, so pointing it at the unstable input breaks
    # evaluation. Keep this pair in sync with nix-darwin below.
    nixpkgs-darwin.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    home-manager-darwin.url = "github:nix-community/home-manager/release-26.05";
    home-manager-darwin.inputs.nixpkgs.follows = "nixpkgs-darwin";
    # Upstream dropped x86_64-darwin from the prebuilt index in July 2026;
    # pin the last rev that still ships it (darwin only).
    nix-index-database-darwin.url = "github:nix-community/nix-index-database/fab14c7b63499d57cb6673d5690168c3ec42b99a";
    nix-index-database-darwin.inputs.nixpkgs.follows = "nixpkgs-darwin";

    # bin_finder_ai — the household-inventory AI service (photograph an object, describe it,
    # file it into HomeBox).
    #
    # SSH, not https, and private: colmena deploys historian with `buildOnTarget = true`, so
    # **historian itself evaluates this flake** and must be able to fetch the input. That rules out
    # both a `path:`/absolute-path input (the path exists only on one machine) and an https URL to
    # a private repo (no credentials on historian, and no way to prompt).
    #
    # SSH works because historian can already reach github.com as this user, which is the same
    # mechanism the other private inputs here rely on.
    bin-finder-ai.url = "git+ssh://git@github.com/mccartykim/bin_finder_ai.git";
    bin-finder-ai.inputs.nixpkgs.follows = "nixpkgs";

    # priority_bot — the task queue behind the desk display. Same delivery as
    # bin-finder-ai: colmena builds on historian, so historian evaluates this
    # flake and must fetch the input itself. That rules out a path: input.
    priority-bot.url = "git+ssh://git@github.com/mccartykim/priority_bot.git";
    priority-bot.inputs.nixpkgs.follows = "nixpkgs";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nix-darwin.url = "github:LnL7/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs-darwin";

    srvos.url = "github:nix-community/srvos";
    srvos.inputs.nixpkgs.follows = "nixpkgs";

    # Lix — community CppNix fork (same store/NAR format, drop-in). The
    # nixos-module swaps nixVersions.stable to Lix across nixpkgs (so the daemon
    # and every nix-dependent tool use Lix) and keeps packages that break or
    # mass-rebuild under Lix (nixd, devenv, nurl, nix-prefetch-git, attic-client,
    # nix-du, nix-init, nixt, prefetch-yarn-deps) on CppNix. We use the
    # lixFromNixpkgs variant: it pulls Lix from nixpkgs' lixPackageSets, which is
    # cached on cache.nixos.org — no Lix source input, no local Lix build, no
    # extra binary cache. CUDA/standard derivations are unaffected (they don't
    # take the Nix implementation as a build input), so cache.nixos-cuda.org and
    # cache.nixos.org hits are preserved.
    # Pinned to the module's 2.95 commit (c0f7fd4) rather than the floating
    # archive/main.tar.gz. Lix's docs say the overlay version should match the
    # major Lix version, and nixpkgs here ships Lix 2.95.x, so the module must
    # target 2.95. The floating `main` tarball already targets 2.96 (unreleased):
    # its overlay looks up lixPackageSets.lix_2_96 — absent from nixpkgs — which
    # emits a "major version mismatch" warning and leaves a latent nix-eval-jobs
    # attr that throws if ever forced. Pinning to 2.95 (which uses lix_2_95,
    # present in nixpkgs) eliminates both. Bump this rev when nixpkgs moves to
    # Lix 2.96+.
    lix-module = {
      url = "git+https://git.lix.systems/lix-project/nixos-module?rev=c0f7fd423f73c6561bf610a9b7a464cba560c5f5";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    copyparty.url = "github:9001/copyparty";

    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";

    # buildbot-nix for CI (master on rich-evans, worker on historian)
    buildbot-nix.url = "github:nix-community/buildbot-nix";
    buildbot-nix.inputs.nixpkgs.follows = "nixpkgs";

    # System-manager for non-NixOS hosts (e.g., Oracle VM lighthouse)
    system-manager.url = "github:numtide/system-manager";
    system-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Generic claude-code wrapper generator (mkClaudeWrapper). Exposes
    # overlays.default so pkgs.mkClaudeWrapper reaches home/modules/ai-tools.nix.
    claude-wrapper.url = "github:mccartykim/claude-wrapper";
    claude-wrapper.inputs.nixpkgs.follows = "nixpkgs";

    # All private mccartykim/* inputs use git+https:// so the buildbot
    # worker's PAT (in /var/lib/buildbot-worker/.netrc) can authenticate
    # the fetch. ssh:// would need an SSH key on the worker, which we
    # don't have wired up; the github: short-form would use the
    # archive/<rev>.tar.gz URL, which fine-grained PATs cannot read.
    # git+https:// is the scheme that works with our existing auth.
    mist-blog.url = "git+ssh://git@github.com/mccartykim/mist-blog.git";
    mist-blog.inputs.nixpkgs.follows = "nixpkgs";

    # Private blog content tree (not a flake — just markdown sources).
    # Consumed by services.mist-blog via BLOG_CONTENT_DIR.
    kimb-blog-content.url = "git+ssh://git@github.com/mccartykim/kimb-blog-content.git";
    kimb-blog-content.flake = false;

    # Knitwork — decentralized knitting/crochet app on AT Proto (lexicon host +
    # firehose indexer). Serves dev.kimb.knit.* lexicons and self-fills its
    # SQLite index from the relay firehose. Same git+ssh convention as mist-blog.
    knitwork.url = "git+ssh://git@github.com/mccartykim/knitwork.git";
    knitwork.inputs.nixpkgs.follows = "nixpkgs";

    # The knitwork_frontend repo (KMP/Compose wasmJs SPA). Consumed only for its
    # source tree — the knit-web nspawn container builds the SPA at runtime —
    # so it's a plain (non-flake) checkout (mirrors kimb-blog-content): no
    # flake.nix required at the pinned rev. The frontend's own flake handles
    # only its devShell + compile-check, unrelated to this deploy.
    knitwork-frontend.url = "git+ssh://git@github.com/mccartykim/knitwork_frontend.git";
    knitwork-frontend.flake = false;

    # Media classifier for Jellyfin library organization
    media-classifier.url = "git+ssh://git@github.com/mccartykim/media-classifier.git";
    media-classifier.inputs.nixpkgs.follows = "nixpkgs";

    # Borges — EPUB-first ebook server (Go). NixOS module + package live in the
    # flake; systems-flake runs it as a host service on rich-evans and reverse-
    # proxies via maitred at borges.kimb.dev (services.borges.*). Same git+ssh
    # convention as knitwork/media-classifier.
    borges.url = "git+ssh://git@github.com/mccartykim/borges_book_warehouse.git";
    borges.inputs.nixpkgs.follows = "nixpkgs";

    # keyed james bible — keys a question into a span of KJV verses by chaining
    # Jev (TypeSafe System One) Choice questions down book -> chapter -> verse,
    # then clipping the passage from a local KJV corpus. Pure-Python stdlib
    # service (package only, no NixOS module); systems-flake runs it as a host
    # service on historian at kjb.kimb.dev (services.kjb.*). Same git+ssh
    # convention as borges/media-classifier.
    keyed-james-bible.url = "git+ssh://git@github.com/mccartykim/keyed_james_bible.git";
    keyed-james-bible.inputs.nixpkgs.follows = "nixpkgs";

    # Colmena, as a flake input. Needed because colmena 0.5 evaluates flakes
    # directly and expects `colmena.lib.makeHive` to build its hive output;
    # hand-writing the `{__schema, meta, nodes}` shape is not the supported path.
    colmena.url = "github:nix-community/colmena";
    colmena.inputs.nixpkgs.follows = "nixpkgs";

    # org-agent + org-life-coach (life-coach agent stack)
    org-agent.url = "git+ssh://git@github.com/mccartykim/org-agent.git";
    org-agent.inputs.nixpkgs.follows = "nixpkgs";
    org-life-coach = {
      url = "git+ssh://git@github.com/mccartykim/org-life-coach.git";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        org-agent.follows = "org-agent";
      };
    };

    # === Lifecoach + vacuum sidekick ===
    # Self-contained flakes (each resolves its own package from pkgs.system,
    # nixosModules.default, no extraSpecialArgs, no colmena meta.specialArgs
    # change). Both bring their own transitive `organism` input — the CLI
    # primitive (bin/organic) — so this repo declares no direct `organism`
    # input. The 11 character "bridge officer" flakes that used to be
    # aggregated behind a single `bridge-crew` input (plus the 40k_bridge
    # `bridge-crew-src` source tree for org-bridge/vox-bridge) were removed
    # wholesale — see docs/lifecoach-handoff.md for the removal record.
    lifecoach-organism.url = "git+ssh://git@github.com/mccartykim/lifecoach_organism.git";
    lifecoach-organism.inputs.nixpkgs.follows = "nixpkgs";
    vacuum-organism.url = "git+ssh://git@github.com/mccartykim/vacuum_organism.git";
    vacuum-organism.inputs.nixpkgs.follows = "nixpkgs";

    org-crm = {
      url = "git+ssh://git@github.com/mccartykim/org_crm.git";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        org-agent.follows = "org-agent";
      };
    };

    nixos-facter-modules.url = "github:nix-community/nixos-facter-modules";

    # Eden nightly (Switch emulator from upstream master)
    eden-nightly-flake.url = "github:mccartykim/eden-nightly-flake";
    eden-nightly-flake.inputs.nixpkgs.follows = "nixpkgs";

    # Jovian NixOS for Steam Deck
    jovian-nixos.url = "github:Jovian-Experiments/Jovian-NixOS";
    jovian-nixos.inputs.nixpkgs.follows = "nixpkgs";

    # Qwen3-TTS CUDA inference server (faster-qwen3-tts via uv2nix).
    qwen3-tts-cuda.url = "git+ssh://git@github.com/mccartykim/qwen3-tts-cuda-flake.git";
    qwen3-tts-cuda.inputs.nixpkgs.follows = "nixpkgs";

    # Generic restic-to-B2 backup module. systems-flake personalizes it
    # in modules/restic-backup.nix with kimb-specific paths + repo + secrets.
    restic-b2-backup.url = "git+ssh://git@github.com/mccartykim/restic-b2-backup-flake.git";

    # Generic Cloudflare dynamic DNS (inadyn) module. systems-flake
    # personalizes it in hosts/maitred/dns-update.nix with the kimb.dev
    # zone + agenix-managed API token.
    cloudflare-ddns.url = "git+ssh://git@github.com/mccartykim/cloudflare-ddns-flake.git";

    # Firefox Nightly
    firefox-nightly.url = "github:nix-community/flake-firefox-nightly";
    firefox-nightly.inputs.nixpkgs.follows = "nixpkgs";

    # Infrastructure/network diagram generator from NixOS configs
    nix-topology.url = "github:oddlama/nix-topology";
    nix-topology.inputs.nixpkgs.follows = "nixpkgs";

    # Doom Emacs as a Nix derivation — built once on historian/marshmallow,
    # creme substitutes from binary cache. Eliminates per-host doom sync.
    # Cachix substituter (doom-emacs-unstraightened.cachix.org) is wired in
    # creme's config; user doomdir lives at hosts/creme/doom.d/.
    nix-doom-emacs-unstraightened.url = "github:marienz/nix-doom-emacs-unstraightened";
    nix-doom-emacs-unstraightened.inputs.nixpkgs.follows = "nixpkgs";

    # Stylix: derives a base16 colorscheme from a wallpaper image and
    # applies it across the desktop (gtk, qt, terminals, vim, etc.).
    # Wallpaper itself is built locally from the PDX-carpet SVG via
    # pkgs/pdx-wallpaper.
    stylix.url = "github:danth/stylix";
    stylix.inputs.nixpkgs.follows = "nixpkgs";

    # Hermes Agent — the AI agent framework this fleet's agent profiles run on.
    # Phase 2 of the hermes→historian migration (docs/hermes-historian-migration-prd.md):
    # one module instance on historian serves all five profiles via the gateway
    # multiplexer. Public repo; nixpkgs NOT followed — the module resolves its
    # own package from its flake's inputs.self.packages (uv2nix Python env),
    # and following nixpkgs would rebuild that env against a different tree.
    # Tier 2 platform: pin, bump deliberately, never as a flake-bump rider.
    hermes-agent.url = "github:NousResearch/hermes-agent";
  };

  outputs = {
    self,
    nixpkgs,
    flake-parts,
    copyparty,
    home-manager,
    nixos-hardware,
    nil-flake,
    nix-darwin,
    srvos,
    nix-index-database,
    disko,
    agenix,
    nixos-facter-modules,
    system-manager,
    jovian-nixos,
    eden-nightly-flake,
    nix-topology,
    ...
  } @ inputs:
    flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [
        ./flake-modules # Modularized flake configuration
        nix-topology.flakeModule
      ];

      systems = ["x86_64-linux" "aarch64-linux"];

      perSystem = {
        config,
        self',
        inputs',
        pkgs,
        system,
        ...
      }: let
        inherit (nixpkgs) lib;
      in {
        topology.modules = [
          ./topology.nix
        ];

        # Per-system packages
        packages = lib.optionalAttrs (system == "x86_64-linux" || system == "aarch64-linux") {
          # ESPHome firmware builds (exposed at top level for convenience)
          esp32-cam-01-firmware = pkgs.callPackage ./pkgs/esp32-firmware.nix {};

          # Warewoolf: minimalist Electron novel-writing app.
          # Uses nixpkgs's default `electron` (latest stable) — upstream's
          # `electron ^18` constraint in package.json is long EOL and we
          # skip the bundled download via ELECTRON_SKIP_BINARY_DOWNLOAD.
          warewoolf = pkgs.callPackage ./pkgs/warewoolf {};

          # Custom-patched libreboot for Dell Latitude E6400 with nic3-14159's
          # mec5035-acpi commits (battery + AC + brightness Fn keys). See
          # pkgs/libreboot-e6400-mec5035/default.nix for the full story.
          libreboot-e6400-mec5035 = pkgs.callPackage ./pkgs/libreboot-e6400-mec5035 {};

          # DeepSeek Harness CLI. Supplied by pkgs.deepseek-harness; re-exported
          # as `nix build .#dsh` for a one-off run without a host deploy.
          dsh = pkgs.deepseek-harness;
        };

        # Formatter
        formatter = pkgs.alejandra;

        # Dev shells
        devShells = let
          # Repo-specific CLI tools only available inside the systems-flake devShell
          shellApps = [
            # flu: nix flake update + auto-describe
            # Usage: flu nixpkgs → updates nixpkgs input, commits "chore: flake bump nixpkgs"
            #        flu          → updates all inputs, commits "chore: flake lock update"
            (pkgs.writeShellApplication {
              name = "flu";
              runtimeInputs = [pkgs.nix];
              text = ''
                if [ $# -ge 1 ]; then
                  nix flake update "$1" && jj desc -m "chore: flake bump $1"
                else
                  nix flake update && jj desc -m "chore: flake lock update"
                fi
              '';
            })

            # deploy: colmena deploy shorthand. Uses the experimental streaming
            # evaluator (--evaluator streaming, nix-eval-jobs): nodes evaluate in
            # parallel and each node's deploy kicks off as soon as it finishes
            # evaluating, instead of waiting for all nodes to eval. Verified
            # compatible with the legacy flake.colmena output on colmena 0.4.
            # Usage: deploy historian         → colmena apply --evaluator streaming --on historian
            #        deploy historian,maitred → colmena apply --evaluator streaming --on historian,maitred
            (pkgs.writeShellApplication {
              name = "deploy";
              runtimeInputs = [pkgs.colmena];
              text = ''
                colmena apply --evaluator streaming --on "$@"
              '';
            })

            # nb: nix build piped through nom
            # Usage: nb .#nixosConfigurations.historian → nix build .#nixosConfigurations.historian 2>&1 | nom
            (pkgs.writeShellApplication {
              name = "nb";
              runtimeInputs = [pkgs.nix pkgs.nix-output-monitor];
              text = ''
                nix build "$@" 2>&1 | nom
              '';
            })

            # nswitch: nh os switch shorthand
            # Usage: nswitch historian → nh os switch .#nixosConfigurations.historian
            #        nswitch historian --target-host historian.nebula
            (pkgs.writeShellApplication {
              name = "nswitch";
              runtimeInputs = [pkgs.nh];
              text = ''
                host="$1"; shift
                nh os switch ".#nixosConfigurations.$host" "$@"
              '';
            })

            # nbuild: nh os build shorthand
            # Usage: nbuild historian → nh os build .#nixosConfigurations.historian
            (pkgs.writeShellApplication {
              name = "nbuild";
              runtimeInputs = [pkgs.nh];
              text = ''
                host="$1"; shift
                nh os build ".#nixosConfigurations.$host" "$@"
              '';
            })
          ];
        in
          lib.optionalAttrs (system == "x86_64-linux" || system == "aarch64-linux") {
            default = pkgs.mkShell {
              packages =
                [
                  pkgs.tealdeer
                  pkgs.colmena
                  pkgs.esphome # ESP32/ESP8266 firmware builder
                  pkgs.esptool # ESP32/ESP8266 flasher
                  pkgs.age # age encryption tool
                  pkgs.age-plugin-yubikey # YubiKey support for age encryption
                  pkgs.nix-output-monitor # nom - for nb command
                ]
                ++ shellApps;
            };
          };

        # Apps for common tasks
        apps = lib.optionalAttrs (system == "x86_64-linux" || system == "aarch64-linux") {
          flash-esp32-cam-01 = {
            type = "app";
            program = toString (pkgs.writeShellScript "flash-esp32-cam-01" ''
              set -e
              PORT=''${1:-/dev/ttyUSB0}

              echo "Building ESP32-CAM-01 firmware..."
              nix build .#esp32-cam-01-firmware

              FIRMWARE="result/esp32-cam-01/.pioenvs/esp32-cam-01/firmware.bin"

              if [ ! -f "$FIRMWARE" ]; then
                echo "Error: Firmware not found at $FIRMWARE"
                exit 1
              fi

              echo "Flashing to $PORT..."
              ${pkgs.esptool}/bin/esptool.py \
                --port "$PORT" \
                --baud 460800 \
                write_flash \
                0x10000 "$FIRMWARE"

              echo "Flash complete! Reset the ESP32-CAM to boot."
            '');
          };

          # Generate nebula certificates from YubiKey-encrypted CA
          generate-nebula-certs = let
            registry = import ./hosts/nebula-registry.nix;
            # Hosts with both IP and publicKey can have certs generated
            # (includes oracle now that its key is in the registry)
            nebulaHosts =
              lib.filterAttrs
              (name: cfg: cfg ? ip && cfg.ip != null && cfg ? publicKey && cfg.publicKey != null)
              registry.nodes;
            bootstrapKey = registry.bootstrap;

            # Build host info as shell-parseable data
            hostData =
              lib.mapAttrsToList (name: cfg: {
                inherit name;
                inherit (cfg) ip;
                groups = cfg.groups or [];
                inherit (cfg) publicKey;
              })
              nebulaHosts;
          in {
            type = "app";
            program = toString (
              import ./scripts/generate-nebula-certs.nix {
                inherit pkgs lib hostData bootstrapKey;
              }
            );
          };
        };

        # Flake checks - runs via `nix flake check`
        checks = lib.optionalAttrs (system == "x86_64-linux") ({
            # VM tests
            minimal-test = import ./tests/minimal-test.nix {inherit pkgs;};
            network-test = import ./tests/network-test.nix {inherit pkgs;};
            working-vm-test = import ./tests/working-vm-test.nix {inherit pkgs;};
            xen-domu-network-test = import ./tests/xen-domu-network-test.nix {inherit pkgs;};

            # Configuration evaluation tests (fast - no VM)
            # buildbot-nix builds every .#checks attr on each commit, so adding a
            # host's toplevel here means CI will catch breakage for that host.

            # Fish functions eval check: verifies the fish-functions module produces
            # the expected function definitions. Runs in seconds, no VM needed.
            eval-fish-functions = let
              # Test the module in isolation with includeJjPrompt = true
              testConfig = {
                imports = [./home/modules/fish-functions.nix];
                modules.fish-functions = {
                  enable = true;
                  includeJjPrompt = true;
                };
                programs.fish.enable = true;
                home.username = "test";
                home.homeDirectory = "/home/test";
                home.stateVersion = "24.11";
                programs.home-manager.enable = true;
              };
              hmLib = inputs.home-manager.lib;
              eval = hmLib.homeManagerConfiguration {
                pkgs = pkgs;
                modules = [testConfig];
              };
              functions = eval.config.programs.fish.functions;
              # Verify each function body contains the expected substring
              expectedSubstrings = {
                jd = "jj desc -m";
                nr = "nix run nixpkgs";
                ns = "nix shell nixpkgs";
                nru = "NIXPKGS_ALLOW_UNFREE";
                nsu = "NIXPKGS_ALLOW_UNFREE";
                cb = "fish_clipboard_copy";
                fish_jj_prompt = "jj log";
                fish_vcs_prompt = "fish_jj_prompt";
              };
              # Build a list of (name, expected, actual) for any mismatches
              mismatches =
                lib.filter
                (m: m != null)
                (lib.mapAttrsToList (name: expected:
                  if lib.hasInfix expected (functions.${name} or "")
                  then null
                  else {
                    inherit name expected;
                    actual = functions.${name} or "(missing)";
                  })
                expectedSubstrings);
            in
              pkgs.runCommand "eval-fish-functions" {} ''
                ${lib.concatMapStrings (m: ''
                    echo "FAIL: ${m.name} expected '${m.expected}' in '${m.actual}'"
                  '')
                  mismatches}
                ${
                  if mismatches == []
                  then "echo 'All ${toString (builtins.length (builtins.attrNames expectedSubstrings))} fish functions verified' > $out"
                  else "echo 'FAIL: ${toString (builtins.length mismatches)} function(s) mismatched' >&2; exit 1"
                }
              '';

            # Fish syntax validation: runs fish --no-execute on the generated
            # config to catch syntax errors that string checks would miss.
            eval-fish-syntax = let
              testConfig = {
                imports = [./home/modules/fish-functions.nix];
                modules.fish-functions = {
                  enable = true;
                  includeJjPrompt = true;
                };
                programs.fish.enable = true;
                home.username = "test";
                home.homeDirectory = "/home/test";
                home.stateVersion = "24.11";
                programs.home-manager.enable = true;
              };
              hmLib = inputs.home-manager.lib;
              eval = hmLib.homeManagerConfiguration {
                pkgs = pkgs;
                modules = [testConfig];
              };
              # Collect all generated fish function files
              fishFiles = eval.config.home.file;
              # Get the generated fish config directory
              fishFuncDir = "${eval.config.xdg.configFile."fish/functions".source or eval.config.programs.fish.functions}";
            in
              pkgs.runCommand "eval-fish-syntax" {
                nativeBuildInputs = [pkgs.fish];
              } ''
                # Validate each function definition by sourcing it with fish --no-execute
                errors=0
                ${lib.concatStrings (lib.mapAttrsToList (name: body: ''
                    # Write function to a temp file and validate syntax
                    cat > function_test.fish << 'FISHEOF'
                    function ${name}
                      ${body}
                    end
                    FISHEOF
                    if ! fish --no-execute function_test.fish 2>&1; then
                      echo "FAIL: fish syntax error in function '${name}'"
                      errors=$((errors + 1))
                    else
                      echo "OK: ${name}"
                    fi
                    rm function_test.fish
                  '')
                  eval.config.programs.fish.functions)}

                if [ $errors -gt 0 ]; then
                  echo "FAIL: $errors function(s) had syntax errors"
                  exit 1
                fi
                echo "All fish functions passed syntax validation" > $out
              '';

            # Eval every nixosConfiguration — auto-tracks hosts, no hand-synced list.
          }
          // lib.mapAttrs' (n: _: lib.nameValuePair "eval-${n}" self.nixosConfigurations.${n}.config.system.build.toplevel) self.nixosConfigurations);
      };

      # All flake outputs (nixosConfigurations, darwinConfigurations, colmena, systemConfigs)
      # are now defined in ./flake-modules/
    };
}
