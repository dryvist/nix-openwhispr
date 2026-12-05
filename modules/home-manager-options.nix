{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.openwhispr;
  rendererSettings = import ./settings.nix { inherit lib pkgs; };
  endpointType = lib.types.submodule {
    options = {
      url = lib.mkOption {
        type = lib.types.str;
        example = "http://127.0.0.1:4100/v1";
        description = "Base URL of an OpenAI-compatible server. A missing `/v1` suffix is added by the app.";
      };
      model = lib.mkOption {
        type = lib.types.str;
        description = "Model name the server serves.";
      };
    };
  };
in
{
  options.programs.openwhispr = {
    enable = lib.mkEnableOption "OpenWhispr";
    version = lib.mkOption {
      type = lib.types.str;
      default = "latest";
      description = "OpenWhispr upstream version ('latest' or specific version string).";
    };
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/openwhispr {
        inherit (cfg) version;
      };
      defaultText = lib.literalExpression "openwhispr.packages.\${system}.default";
      description = "OpenWhispr application package.";
    };
    models = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/openwhispr-models { };
      defaultText = lib.literalExpression "openwhispr.packages.\${system}.models";
      description = "Hash-pinned local models linked into the upstream cache layout.";
    };
    modelBootstrap = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Link the pinned local Whisper, diarization, and semantic-search models.";
    };
    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Launch OpenWhispr when the user logs in.";
    };
    localTranscriptionProvider = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "whisper"
          "parakeet"
        ]
      );
      default = null;
      example = "whisper";
      description = "Local engine pre-warmed by the upstream application at startup.";
    };
    whisperModel = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "base";
      description = "Pinned upstream Whisper model name pre-warmed for local transcription.";
    };
    parakeetModel = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "parakeet-tdt-0.6b-v3";
      description = "Parakeet model pre-warmed when localTranscriptionProvider is parakeet.";
    };
    notesDirectory = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/Users/alice/notes/openwhispr";
      description = ''
        Directory where OpenWhispr writes notes when "Save notes as files" is enabled.
        Symlinks ~/Library/Application Support/open-whispr/notes to this target directory.
      '';
    };
    openaiBaseUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "http://localhost:4000/v1";
      description = "Base URL for local OpenAI-compatible routers (sets OPENAI_BASE_URL).";
    };
    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        DEBUG = "true";
      };
      description = ''
        Extra non-secret environment variables passed to the application session and launchd agent.
        Warning: Do not place API keys, tokens, or credentials here; launchd environment plists
        are readable by any process running under your user account.
      '';
    };
    folders = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "Meetings"
        "clients-acme"
      ];
      description = ''
        Folder names to ensure in the private space of the application database.
        Existing folders are not changed. The application mirrors a name that contains
        a slash to an encoded directory, so use a separator such as `-` for readable
        mirror directories.
      '';
    };
    dictionary = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "Acme Corp" ];
      description = ''
        Words to ensure in the custom dictionary. Matching ignores case, so a word
        that already exists in another case is kept as it is.
      '';
    };
    dictionaryFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/Users/alice/.config/openwhispr/dictionary.txt";
      description = ''
        Absolute runtime path to a text file with one word per line. Blank lines and
        lines that start with `#` are ignored. The file is read at activation, so its
        contents never enter the Nix store.
      '';
    };
    actions = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            kind = lib.mkOption {
              type = lib.types.enum [
                "action"
                "template"
              ];
              default = "action";
              description = "Kind of the action row in the application database.";
            };
            description = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Short description shown with the action.";
            };
            icon = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "notes";
              description = "Icon name. Null uses the application default, `sparkles`.";
            };
            prompt = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Prompt text. Set exactly one of `prompt` or `promptFile`.";
            };
            promptFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = ''
                Absolute runtime path to a file that holds the prompt. The file is read
                at activation, and its contents are used as they are.
              '';
            };
          };
        }
      );
      default = { };
      example = {
        "Summarize meeting" = {
          icon = "notes";
          prompt = "Summarize the meeting in three bullets.";
        };
      };
      description = ''
        Actions and templates to ensure in the application database. The attribute
        name is the action name. A user action is updated when a value differs.
        Built-in actions are never changed.
      '';
    };
    inference = lib.genAttrs (builtins.attrNames rendererSettings.scopePrefixes) (
      scope:
      lib.mkOption {
        type = lib.types.nullOr endpointType;
        default = null;
        description = ''
          Self-hosted OpenAI-compatible endpoint for the `${scope}` scope. When set,
          activation selects **Self-Hosted** for the scope with this URL and model.
          When null, the app keeps whatever is set in its Settings.
        '';
      }
    );
    transcription = lib.mkOption {
      type = lib.types.nullOr endpointType;
      default = null;
      description = ''
        Self-hosted OpenAI-compatible speech-to-text endpoint. When set, activation
        selects **Self-Hosted** transcription with this URL and model.
      '';
    };
    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        cleanupReasoningEffort = "low";
      };
      description = ''
        Raw renderer settings (localStorage keys and string values) to write at
        activation. These win over the values derived from `inference` and
        `transcription`. Activation skips the write while OpenWhispr is running.
      '';
    };
    launchdLabel = lib.mkOption {
      type = lib.types.str;
      default = "com.dryvist.nix-openwhispr";
      description = "Label identifier for the launchd agent plist.";
    };
  };
}
