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
      type = lib.types.enum [
        "qwen"
        "swift"
        "coder"
        "unsloth"
        "gyro"
        "nvfp4"
        "qwen36"
        "ornith"
        "hy4-flash"
        "inkling-2-mini"
        "ling-3.2-air"
        "qwen4-35b-a3b"
      ];
      default = "qwen";
      description =
        "Model family. One of:
"
        + "  qwen        - Qwen3.8-Flash-Next (the original model)
"
        + "  swift       - Swift 1.5 (UkisAI's fine-tune of Qwen3.8-Flash-Next)
"
        + "  coder       - Qwen3.8-Flash-Next Coder (half the experts, code-focused)
"
        + "  unsloth     - Qwen3.8-Flash-Next (Unsloth UD quants)
"
        + "  gyro        - Qwen3.8-Flash-Next Gyro (agentionai)
"
        + "  nvfp4       - Qwen3.8-Flash-Next NVFP4 (NVIDIA FP4)
"
        + "  qwen36      - Qwen3.6-35B-A3B (smaller cousin, MTP + pictures)
"
        + "  ornith      - Ornith-1.5-35B-A3B (same engine path as qwen36)
"
        + "  hy4-flash   - Tencent Hy4-Flash (220B-A12B, own shape engine)
"
        + "  inkling-2-mini - Thinking Machines Inkling-2-Mini (own shape engine)
"
        + "  ling-3.2-air  - inclusionAI Ling-3.2-Air (104B-A7.4B, own shape engine)
"
        + "  qwen4-35b-a3b - Qwen4-35B-A3B (35B-A3B, own shape engine)
"
        + "Note: hy4-flash, inkling-2-mini, ling-3.2-air and qwen4-35b-a3b run on their own shape engines and need `build = true`.";
    };
    model = lib.mkOption {
      type = lib.types.str;
      default = "Q2_0";
      description =
        "Model variant. The valid values depend on the family:
"
        + "  qwen:        Q2_0, IQ2_XS, IQ3_XXS, IQ3_S
"
        + "  swift:       Q2_0, IQ2_XS, IQ3_XXS, IQ3_S
"
        + "  coder:       IQ1_M
"
        + "  unsloth:     UD-IQ1_M, UD-Q2_0, UD-IQ2_XS, UD-Q2_K_XL, UD-IQ3_XXS, UD-Q3_K_XL, UD-IQ4_XS, UD-IQ4_XS-v31, UD-Q4_K_XL, UD-Q5_K_XL, UD-Q6_K_XL, Q8_0
"
        + "  gyro:        Gyro-S, Gyro-M
"
        + "  nvfp4:       NVFP4, NVFP4-NVIDIA, NVFP4-QAD (NVIDIA only)
"
        + "  qwen36:      UD-Q4_K_XL, UD-Q6_K_XL, Q8_0
"
        + "  ornith:      Q4_K_M, Q5_K_M, Q6_K, Q8_0
"
        + "  hy4-flash:   SQ-128, SQ-96, SQ-64, Q4_K_M_MTP_Q8_0, Q4_K_M_MTP_Q8_0_Prune25
"
        + "  inkling-2-mini: SQ-20, SQ-15, SQ-10, GSQ-RCO-IQ3_S, UD-Q4_K_XL
"
        + "                 (legacy, kept only if already installed: UD-Q8_K_XL, UD-Q4_K_M, UD-IQ4_XS, UD-Q3_K_XL, UD-IQ3_XXS, UD-Q2_K_XL, UD-IQ2_XXS, UD-IQ1_M, UD-IQ1_S)
"
        + "  ling-3.2-air: SQ-96
"
        + "  qwen4-35b-a3b: Compact, Balanced, Ultra, UD-Q4_K_XL, UD-IQ4_XS, UD-IQ3_XXS, UD-Q5_K_XL, UD-Q6_K_XL, UD-Q8_K_XL, GSQ-RCO-IQ2_S, GSQ-RCO-IQ3_XXS, GSQ-RCO-IQ3_S";
    };
    context = lib.mkOption {
      type = lib.types.int;
      default = 32768;
      description = "Context window in tokens (e.g. 32768, 65536, 131072)";
    };
    vision = lib.mkOption {
      type = lib.types.enum [
        "yes"
        "no"
        "none"
        "gpu"
        "cpu"
      ];
      default = "no";
      description = "Read images: yes, no, none, gpu (GPU encoder) or cpu (CPU encoder)";
    };
    mtp = lib.mkOption {
      type = lib.types.enum [
        "on"
        "off"
        "auto"
      ];
      default = "auto";
      description = "MTP / draft-layer: on, off or auto (let setup decide)";
    };
    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "$HOME/.local/share/strata-data";
      description = "Path for model files (~8-190 GB depending on family and model)";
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
      type = lib.types.enum [
        "cuda"
        "hip"
        "sycl"
      ];
      default = "hip";
      description = "Engine backend: cuda (NVIDIA), hip (AMD) or sycl (Intel)";
    };
    gpu = lib.mkOption {
      type = lib.types.str;
      default = "0";
      description = "GPU index (as nvidia-smi or rocminfo numbers them)";
    };
    gpuarch = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "HIP GPU architecture for the engine build (e.g. gfx1030, or several as gfx1030;gfx1031). null = the GPU detected at setup time. HIP backend only.";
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
    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Extra engine arguments, written into the run config's "user_args" and applied over
        Strata's own generated args at every start (they survive setup re-runs and rebuilds).
        These are engine flags, not setup.sh flags — e.g.
        [ "--expert-cache", "4500" ] pins how many experts stay in VRAM (the number is expert
        slots, not MiB; "auto" lets Strata pick), or [ "--kv-resident", "16384" ] pins the
        resident KV window. Values are flat argv entries: a flag and its value as separate
        list items.
      '';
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
        gpuarch = config.programs.strata.gpuarch;
        yes = config.programs.strata.yes;
        build = config.programs.strata.build;
        extraArgs = config.programs.strata.extraArgs;
      })
    ];
  };
}
