{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  # Config knobs for Strata, carried inside the package repo.
  # The user sets these in programs.strata; the package (inputs.strata) bakes them
  # into the wrapper. The config side only needs the package reference and the block.

  options.programs.strata = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install the Strata package";
    };
    family = lib.mkOption {
      type = lib.types.str;
      default = "qwen";
      description = "Model family: qwen, swift, coder, unsloth, gyro, nvfp4, qwen36, ornith, hy4-flash, inkling-2-mini, ling-3.2-air, qwen4-35b-a3b";
    };
    model = lib.mkOption {
      type = lib.types.str;
      default = "Q2_0";
      description = "Model variant: Q2_0, IQ2_XS, IQ3_XXS, IQ3_S, IQ1_M, UD-IQ4_XS, UD-Q4_K_XL, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0, ...";
    };
    context = lib.mkOption {
      type = lib.types.int;
      default = 32768;
      description = "Context window in tokens (e.g. 32768, 65536, 131072)";
    };
    vision = lib.mkOption {
      type = lib.types.str;
      default = "no";
      description = "Vision: yes, no, none, gpu, cpu";
    };
    mtp = lib.mkOption {
      type = lib.types.str;
      default = "auto";
      description = "MTP draft layer: on, off, auto";
    };
    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "$HOME/.local/share/strata-data";
      description = "Path for model files (~70-120 GB)";
    };
    parallel = lib.mkOption {
      type = lib.types.int;
      default = 1;
      description = "Up to N requests decode together (batch slots)";
    };
    port = lib.mkOption {
      type = lib.types.int;
      default = 8080;
      description = "Server port";
    };
    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Server listen address: 127.0.0.1 = this PC only";
    };
    backend = lib.mkOption {
      type = lib.types.str;
      default = "hip";
      description = "Engine backend: cuda, hip, sycl";
    };
    gpu = lib.mkOption {
      type = lib.types.str;
      default = "0";
      description = "GPU index (as nvidia-smi or rocminfo numbers them)";
    };
    yes = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Accept the recommended answers automatically";
    };
    build = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Compile the engine locally (--build) instead of downloading a prebuilt one. Required for the inkling-2-mini / hy4-flash / ling-3.2-air / qwen4-35b-a3b shape engines";
    };

    # Sampling parameters: server config keys, not setup.sh flags. setup.py keeps
    # the "sampling" block (it does not write it); these defaults seed it.
    sampling = {
      temperature = lib.mkOption {
        type = lib.types.float;
        default = 1.0;
        description = "Sampling temperature";
      };
      topK = lib.mkOption {
        type = lib.types.int;
        default = 20;
        description = "Top-K sampling";
      };
      topP = lib.mkOption {
        type = lib.types.float;
        default = 0.95;
        description = "Top-P (nucleus) sampling";
      };
      minP = lib.mkOption {
        type = lib.types.float;
        default = 0.0;
        description = "Min-P sampling";
      };
      presencePenalty = lib.mkOption {
        type = lib.types.float;
        default = 0.0;
        description = "Presence penalty";
      };
      repetitionPenalty = lib.mkOption {
        type = lib.types.float;
        default = 1.0;
        description = "Repetition penalty";
      };
    };
  };

  config = {
    # Wire the package into systemPackages, called with the config's flags.
    environment.systemPackages = lib.optionals config.programs.strata.enable [
      (inputs.strata.packages.${pkgs.stdenv.hostPlatform.system}.strata {
        family = config.programs.strata.family;
        model = config.programs.strata.model;
        context = config.programs.strata.context;
        vision = config.programs.strata.vision;
        mtp = config.programs.strata.mtp;
        dataDir = config.programs.strata.dataDir;
        parallel = config.programs.strata.parallel;
        port = config.programs.strata.port;
        host = config.programs.strata.host;
        backend = config.programs.strata.backend;
        gpu = config.programs.strata.gpu;
        yes = config.programs.strata.yes;
        build = config.programs.strata.build;
      })
    ];
  };
}
