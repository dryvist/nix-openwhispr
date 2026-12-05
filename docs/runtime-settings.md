# Runtime settings

OpenWhispr combines declarative Nix packaging with macOS-managed state:

- **Declarative (managed by Nix and Home Manager)**:
  - Application binary packaging and version pinning.
  - Hash-pinned baseline model cache layout in `~/.cache/openwhispr/`, with
    `modelBootstrap`.
  - User launch agent lifecycle
    (`~/Library/LaunchAgents/com.dryvist.nix-openwhispr.plist`), with
    `autoStart`.
  - Session and launch agent environment variables
    (`LOCAL_TRANSCRIPTION_PROVIDER`, `LOCAL_WHISPER_MODEL`, `PARAKEET_MODEL`,
    `OPENAI_BASE_URL`, and custom `environment`), each only when its option is
    set.
  - Target directory symlink for notes
    (`~/Library/Application Support/open-whispr/notes` -> `cfg.notesDirectory`).
  - Folders, dictionary words, and actions in the application database, when
    configured (see [Declarative app data](#declarative-app-data)).
  - Self-hosted model endpoints and other app settings, when configured (see
    [Declarative settings](#declarative-settings)).

- **One-time UI configuration (set once in OpenWhispr Settings)**:
  - **Processing mode**: When no endpoint options are set, open Settings and
    choose **Local** or **Self-hosted** for each scope. OpenWhispr posts
    transcription to `<base>/audio/transcriptions` and chat scopes to
    `<base>/chat/completions`. With every scope self-hosted, OpenWhispr stops
    its bundled Whisper/Parakeet and LLM servers. Enable
    `programs.openwhispr.modelBootstrap` only when a scope stays on
    **Local**.
  - **Save notes as files**: In Settings > Notes, enable **Save notes as
    files**. When enabled, OpenWhispr writes markdown notes to
    `~/Library/Application Support/open-whispr/notes`, which points to your
    configured `notesDirectory`.
  - **macOS system permissions**: Grant Microphone, Accessibility, Input
    Monitoring, and System Audio permissions in macOS System Settings when
    prompted on first use.

The package preserves and verifies the upstream Developer ID signature and
notarization; it does not replace them with an ad-hoc signature. `models.json`
records the helper and model provenance used by the pinned release.

With `modelBootstrap`, Home Manager links the pinned Whisper, diarization, and
semantic-search models. Parakeet and local LLM models remain owned by the
upstream model manager or the consuming `nix-ai`/`nix-darwin` configuration;
this package does not duplicate or scan the shared Hugging Face/MLX cache.

## Declarative app data

Activation writes the configured folders, dictionary words, and actions into
the application database at
`~/Library/Application Support/open-whispr/transcriptions.db`. The step runs
only when one of these options is set.

- Folders go to the private space with no account. A missing folder is added.
  A soft-deleted folder is restored when no active folder has the same name.
- Dictionary words go to the custom dictionary. A soft-deleted word is restored
  when no active word matches it, ignoring case.
- Actions match by name. A user action is updated when a value differs. A
  built-in action is never changed, and a configured name that a built-in
  action uses is skipped.
- The step never deletes or renames a row. A second run changes nothing when
  the data already matches.

The step skips and leaves the database unchanged when the database file is
missing, when OpenWhispr is running, or when a runtime file cannot be read. When
OpenWhispr is running, the message names the command that applies the data
after you quit it. A failed write rolls back, prints an error, and lets
activation continue.

The step writes the application database directly. Upstream does not document
that schema, so a future upstream release can change it.

File options are runtime paths. The module reads them at activation and never
copies their contents into the Nix store. Inline `prompt` values are stored in
the Nix store.

## Declarative settings

OpenWhispr keeps its model settings in the app's own browser storage
(`localStorage`, a LevelDB database under
`~/Library/Application Support/open-whispr/Local Storage/leveldb`). It reads no
file or variable for them at runtime. Activation writes the configured settings
into that store:

```nix
programs.openwhispr = {
  inference = {
    dictationCleanup = { url = "http://127.0.0.1:4100/v1"; model = "fast"; };
    noteFormatting = { url = "http://127.0.0.1:4100/v1"; model = "default"; };
  };
  transcription = { url = "http://127.0.0.1:4100/v1"; model = "speech-to-text"; };
};
```

The scopes are `dictationCleanup`, `noteFormatting` (meeting AI summaries),
`dictationAgent`, `chatIntelligence`, and `dictationTranslation`. Note
formatting falls back to dictation cleanup when it has no model of its own.

Each set scope gets **Self-Hosted** mode, the URL, and the model. A scope left
`null` keeps what the app has. `settings` writes any other key as a string. The
step changes only the configured keys, and a second run changes nothing.

The step skips and leaves the store unchanged while OpenWhispr is running or
before the store exists. The message names the command to run after you quit
the app. A failed write changes no key and lets activation continue.

Upstream does not document these keys, so a future release can rename them.

## Plan-boundary policy

Every locally implementable desktop capability is available without a package
quota: local transcription, local meeting processing, diarization, speaker
fingerprints, local notes/search, and locally configured agents. The upstream
Business and Enterprise plans also include managed cloud transcription, cloud
sync/mobile, hosted API/MCP, organization administration, SSO/SCIM, audit
logs, and retention controls. Those are proprietary account services, so this
repository neither claims to provide them locally nor attempts to bypass their
plans or rate limits.

## First-run permissions

macOS will request microphone, input monitoring, accessibility, and system
audio permissions as features are used. Grant only the permissions required
for the workflows you enable. Verify the installed bundle and launch state with:

```sh
nix run .#verify-local -- "$HOME/Applications/OpenWhispr.app"
```

## Optional homelab routing

Remote inference, vector storage, backups, and MCP/API gateways are optional
extensions. They belong in the owning infrastructure and application
repositories, not in this public client package. A future deployment should
provision infrastructure through OpenTofu, configure services through Ansible,
obtain credentials through OpenBao, and expose only authenticated LAN routes.

The local client must remain fully useful when every remote service is offline.
No recording, transcript, or voice profile is uploaded unless the user
explicitly selects a remote route.
