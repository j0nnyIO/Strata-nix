{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:
{
  # Nix options for the strata setup flags and sampling parameters.
  # The user sets these in their config, and they're baked into the strata wrapper.

  options.strata = {
    # Setup.sh flags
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
      type = lib.types.str;
      default = "32k";
      description = "Context window: 32k, 64k, 128k, or custom";
    };
    vision = lib.mkOption {
      type = lib.types.str;
      default = "off";
      description = "Vision: yes, no, none, gpu, cpu";
    };
    mtp = lib.mkOption {
      type = lib.types.str;
      default = "auto";
      description = "MTP draft layer: on, off, auto";
    };
    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${config.consts.username}/.local/share/strata-data";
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

    # Sampling parameters (these go into the server config, not setup.sh flags)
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
    # Wire the strata package with the user's setup flags
    environment.systemPackages = [
      inputs.strata {
        family = config.strata.family;
        model = config.strata.model;
        context = config.strata.context;
        vision = config.strata.vision;
        mtp = config.strata.mtp;
        dataDir = config.strata.dataDir;
        parallel = "--parallel ${toString config.strata.parallel}";
        port = "--port ${toString config.strata.port}";
        host = "--host ${config.strata.host}";
        backend = "--backend ${config.strata.backend}";
        gpu = "--gpu ${config.strata.gpu}";
        yes = if config.strata.yes then "--yes" else "";
      }
    ];
    
    # Write a config file with sampling defaults before setup.sh runs
    # The config file is at $HOME/.local/share/strata/strata-${config.strata.model}.json
    # setup.py reads this file via upgrade_config
    # setup.py keeps the "sampling" block as it is (doesn't initialize it)
    
    # Write the config file via a systemd service that runs once
    # This happens before setup.sh runs, so setup.py reads the config file
    
    systemd.slices.strata-config = {
      enable = true;
      description = "Write strata config file with sampling defaults";
      after = "default";
      wantedBy = "default";
    };
    
    # The config file is written by setup.sh itself via its upgrade_config function
    # The sampling parameters are managed by runconfig.apply() via the Settings view
    
    # Setup.sh writes the config file from $HOME/.local/share/strata
    # The sampling defaults can be changed later via the web page Settings view
  };
}
