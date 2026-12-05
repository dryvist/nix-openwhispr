{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.openwhispr;
  inherit (cfg) models package;
  app = "${package}/Applications/OpenWhispr.app";
  # The app pre-warms its bundled server at startup whenever the engine variables
  # are set, whatever the transcription mode, so a self-hosted endpoint leaves them out.
  env =
    lib.optionalAttrs (cfg.transcription == null) (
      lib.filterAttrs (_: value: value != null) {
        LOCAL_TRANSCRIPTION_PROVIDER = cfg.localTranscriptionProvider;
        LOCAL_WHISPER_MODEL = cfg.whisperModel;
        PARAKEET_MODEL = cfg.parakeetModel;
      }
    )
    // lib.optionalAttrs (cfg.openaiBaseUrl != null) {
      OPENAI_BASE_URL = cfg.openaiBaseUrl;
    }
    // cfg.environment;
  appData = import ./app-data.nix { inherit lib pkgs; };
  appDatabase = "${config.home.homeDirectory}/Library/Application Support/open-whispr/transcriptions.db";
  actionList = lib.mapAttrsToList (name: action: action // { inherit name; }) cfg.actions;
  hasAppData =
    cfg.folders != [ ] || cfg.dictionary != [ ] || cfg.dictionaryFile != null || cfg.actions != { };
  appDataApply = appData.mkApply {
    inherit (cfg) folders dictionary dictionaryFile;
    actions = actionList;
  };
  rendererSettings = import ./settings.nix { inherit lib pkgs; };
  settingsStore = "${config.home.homeDirectory}/Library/Application Support/open-whispr/Local Storage/leveldb";
  allSettings =
    rendererSettings.mkInferenceSettings {
      scopes = cfg.inference;
      inherit (cfg) transcription;
    }
    // cfg.settings;
  settingsApply = rendererSettings.mkApply { settings = allSettings; };
in
{
  imports = [ ./home-manager-options.nix ];

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.isDarwin;
        message = "nix-openwhispr only supports macOS (darwin) platforms.";
      }
      {
        assertion = cfg.notesDirectory != null -> lib.strings.hasPrefix "/" cfg.notesDirectory;
        message = "programs.openwhispr.notesDirectory must be an absolute path.";
      }
      {
        assertion = lib.all (name: name != "") cfg.folders;
        message = "programs.openwhispr.folders entries must not be empty.";
      }
      {
        assertion = lib.all (word: word != "") cfg.dictionary;
        message = "programs.openwhispr.dictionary entries must not be empty.";
      }
      {
        assertion = cfg.dictionaryFile == null || lib.strings.hasPrefix "/" cfg.dictionaryFile;
        message = "programs.openwhispr.dictionaryFile must be an absolute path.";
      }
      {
        assertion = lib.all (action: action.name != "") actionList;
        message = "programs.openwhispr.actions names must not be empty.";
      }
      {
        assertion = lib.all (action: (action.prompt == null) != (action.promptFile == null)) actionList;
        message = "Each programs.openwhispr.actions entry must set exactly one of prompt or promptFile.";
      }
      {
        assertion = lib.all (
          action: action.promptFile == null || lib.strings.hasPrefix "/" action.promptFile
        ) actionList;
        message = "programs.openwhispr.actions.<name>.promptFile must be an absolute path.";
      }
    ];

    home = {
      packages = [ package ];
      sessionVariables = env;
      activation =
        lib.optionalAttrs hasAppData {
          openwhisprAppData = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            run ${appDataApply}/bin/openwhispr-apply-app-data ${lib.escapeShellArg appDatabase}
          '';
        }
        // lib.optionalAttrs (allSettings != { }) {
          openwhisprSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            run ${settingsApply}/bin/openwhispr-apply-settings ${lib.escapeShellArg settingsStore}
          '';
        };
      file = lib.mkMerge [
        (lib.mkIf cfg.modelBootstrap {
          ".cache/openwhispr/diarization-models/3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx" = {
            source = "${models}/diarization-models/3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx";
            force = true;
          };
          ".cache/openwhispr/diarization-models/sherpa-onnx-pyannote-segmentation-3-0/model.onnx" = {
            source = "${models}/diarization-models/sherpa-onnx-pyannote-segmentation-3-0/model.onnx";
            force = true;
          };
          ".cache/openwhispr/diarization-models/silero_vad.onnx" = {
            source = "${models}/diarization-models/silero_vad.onnx";
            force = true;
          };
          ".cache/openwhispr/embedding-models/all-MiniLM-L6-v2/model.onnx" = {
            source = "${models}/embedding-models/all-MiniLM-L6-v2/model.onnx";
            force = true;
          };
          ".cache/openwhispr/embedding-models/all-MiniLM-L6-v2/tokenizer.json" = {
            source = "${models}/embedding-models/all-MiniLM-L6-v2/tokenizer.json";
            force = true;
          };
          ".cache/openwhispr/whisper-models/ggml-base.bin" = {
            source = "${models}/whisper-models/ggml-base.bin";
            force = true;
          };
        })
        (lib.mkIf (cfg.notesDirectory != null) {
          "Library/Application Support/open-whispr/notes".source =
            config.lib.file.mkOutOfStoreSymlink cfg.notesDirectory;
        })
      ];
    };
    launchd.agents.openwhispr = lib.mkIf cfg.autoStart {
      enable = true;
      config = {
        Label = cfg.launchdLabel;
        ProgramArguments = [ "${app}/Contents/MacOS/OpenWhispr" ];
        EnvironmentVariables = env;
        RunAtLoad = true;
        KeepAlive = {
          SuccessfulExit = false;
        };
        ProcessType = "Interactive";
        ThrottleInterval = 10;
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/OpenWhispr/stdout.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/OpenWhispr/stderr.log";
      };
    };
  };
}
