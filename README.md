# nix-openwhispr

Reproducible Nix packaging and macOS lifecycle integration for
[OpenWhispr](https://github.com/OpenWhispr/openwhispr), a local-first voice
dictation, meeting transcription, speaker identification, and notes application.

This repository packages the upstream application; it does not fork or
reimplement the application. The default path is local processing on macOS.

## What is available locally

The upstream application provides local speech-to-text, meeting capture,
speaker diarization, voice fingerprints, notes, semantic search, local
reasoning, audio import, and a menu-bar/tray application. Local processing is
not subject to the hosted service's word quota.

| Capability | Default path | Boundary |
| --- | --- | --- |
| Dictation and translation | Local models | Uses the Mac's local resources |
| Meeting transcription | Local models | Requires microphone/system-audio permissions |
| Speaker labels and voice fingerprints | Local ONNX models | Best supported on Apple Silicon |
| Notes and semantic search | Local SQLite/vector data | Search quality depends on downloaded models |
| AI agent | Local model or explicit provider | Provider credentials are user-selected |
| API and MCP | Not exposed locally by this upstream desktop release | The hosted API/MCP service is account-backed and rate-limited |
| Team spaces, hosted sharing, billing | Hosted service | Requires the upstream service/account |
| Optional remote inference | Explicit LAN endpoint | Must be configured and authenticated separately |

No local word, duration, speaker-count, retention, or subscription limit is
introduced by this package. Intel Macs are supported for the application where
upstream dependencies permit; upstream currently documents that local speaker
identification and voice fingerprints are unavailable on Intel because of its
ONNX Runtime dependency.

## Installation

```sh
nix run "github:dryvist/nix-openwhispr?ref=v1.11.0"
```

### Standalone Home Manager

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-openwhispr.url = "github:dryvist/nix-openwhispr?ref=v1.11.0";
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      nix-openwhispr,
      ...
    }:
    {
      homeConfigurations."alice" = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-darwin;
        modules = [
          nix-openwhispr.homeManagerModules.default
          {
            programs.openwhispr = {
              enable = true;
              autoStart = true;
              notesDirectory = "/Users/alice/notes/openwhispr";
              openaiBaseUrl = "http://localhost:4000/v1";
            };
          }
        ];
      };
    };
}
```

### nix-darwin integration

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    nix-darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-openwhispr.url = "github:dryvist/nix-openwhispr?ref=v1.11.0";
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-darwin,
      home-manager,
      nix-openwhispr,
      ...
    }:
    {
      darwinConfigurations."my-mac" = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          home-manager.darwinModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              users.alice = {
                imports = [ nix-openwhispr.homeManagerModules.default ];
                programs.openwhispr = {
                  enable = true;
                  autoStart = true;
                  notesDirectory = "/Users/alice/notes/openwhispr";
                  openaiBaseUrl = "http://localhost:4000/v1";
                };
              };
            };
          }
        ];
      };
    };
}
```

Enabling the module alone installs the application and configures nothing. With
`autoStart`, it also manages a user launch agent. The application's own menu bar
controls work with or without the launch agent.

The launch agent starts the application's own named executable directly, so
privacy and background-item entries carry the application's name rather than a
shell or interpreter.

## Usage

Set options under `programs.openwhispr` in a Home Manager configuration. Every
option defaults to a plain upstream install.

### Module options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `programs.openwhispr.enable` | boolean | `false` | Enable OpenWhispr and its Home Manager integration. |
| `programs.openwhispr.version` | string | `"latest"` | Upstream release version to package (`"latest"`, `"1.11.0"`, `"1.8.3"`). |
| `programs.openwhispr.package` | package | `openwhispr.packages.${system}.default` | Application package derivation. |
| `programs.openwhispr.models` | package | `openwhispr.packages.${system}.models` | Local models package linked into upstream cache paths. |
| `programs.openwhispr.modelBootstrap` | boolean | `false` | Link hash-pinned local Whisper, diarization, and search models. |
| `programs.openwhispr.autoStart` | boolean | `false` | Start OpenWhispr at user login via a macOS launchd agent. |
| `programs.openwhispr.launchdLabel` | string | `"com.dryvist.nix-openwhispr"` | Label identifier for the launchd agent plist. |
| `programs.openwhispr.localTranscriptionProvider` | null or enum | `null` | Local engine pre-warmed at startup (`"whisper"` or `"parakeet"`). |
| `programs.openwhispr.whisperModel` | null or string | `null` | Pinned Whisper model pre-warmed for local transcription (`LOCAL_WHISPER_MODEL`). |
| `programs.openwhispr.parakeetModel` | null or string | `null` | Parakeet model pre-warmed when provider is parakeet (`PARAKEET_MODEL`). |
| `programs.openwhispr.notesDirectory` | null or path | `null` | Notes directory linked from `~/Library/Application Support/open-whispr/notes`. |
| `programs.openwhispr.openaiBaseUrl` | null or string | `null` | Base URL for OpenAI-compatible local model router (sets `OPENAI_BASE_URL`). |
| `programs.openwhispr.environment` | attrs of strings | `{}` | Additional non-secret environment variables passed to session and launchd agent. |
| `programs.openwhispr.inference.<scope>` | null or `{ url, model }` | `null` | Self-hosted [scope](docs/runtime-settings.md#declarative-settings) endpoint. |
| `programs.openwhispr.transcription` | null or `{ url, model }` | `null` | Self-hosted OpenAI-compatible speech-to-text endpoint. |
| `programs.openwhispr.settings` | attrs of strings | `{}` | Raw app settings to write. These win over values from `inference` and `transcription`. |
| `programs.openwhispr.folders` | list of strings | `[]` | Folder names to ensure in the application database. A slash stays part of the name. |
| `programs.openwhispr.dictionary` | list of strings | `[]` | Custom dictionary words to ensure. Matching ignores case. |
| `programs.openwhispr.dictionaryFile` | null or path | `null` | Runtime path to a file with one dictionary word per line. Read at activation. |
| `programs.openwhispr.actions` | attrs of submodules | `{}` | Actions and templates to ensure, keyed by action name. Each sets `prompt` or `promptFile`. |

See [runtime settings and policy](docs/runtime-settings.md).

## Development and release

```sh
nix develop
nix flake check --all-systems
nix fmt -- --fail-on-change
./scripts/check-publication.sh
```

Pull requests run on GitHub-hosted Linux and Apple Silicon runners. The release
workflow reserves the Apple Silicon artifact for a disposable Tart macOS VM on
the Mac Studio, using one-job JIT runner registration; this isolated runner
must be provisioned and accepted before a release can use its label. The Intel
compatibility artifact uses a GitHub-hosted Intel macOS runner. The self-hosted
label is restricted to this repository and trusted release refs. Any private
signing material is restricted to reviewed release environments. See
`docs/mac-studio-runner.md` and `docs/acceptance.md`.

## License and upstream provenance

The Nix integration in this repository is MIT licensed. The packaged
application and its bundled dependencies retain their upstream licenses; see
`docs/provenance.md` and the upstream release metadata.
