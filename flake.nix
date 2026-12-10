{
  description = "Strata: the HIP engine build, and setup.sh exposed as the `strata` bin";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      lib = nixpkgs.lib;

      # The same ROCm root and runtime libraries devenv.nix imports for the build.
      rocm = pkgs.rocmPackages;
      rocmRoot = pkgs.symlinkJoin {
        name = "strata-rocm";
        paths = [
          rocm.clr
          rocm.hip-common
          rocm.hipcc
          rocm.llvm.clang
          rocm.rocm-comgr
          rocm.rocm-device-libs
          rocm.rocm-runtime
          rocm.hipblas-common
          rocm.hipblas
          rocm.hipblaslt
          rocm.rocblas
          rocm.rocminfo
        ];
      };

      runtimeLibraries = lib.makeLibraryPath [
        rocm.clr
        rocm.hip-common
        rocm.rocm-comgr
        rocm.rocm-device-libs
        rocm.rocm-runtime
        pkgs.stdenv.cc.cc.lib
        rocm.hipblas-common
        rocm.hipblas
        rocm.hipblaslt
        rocm.rocblas
        pkgs.libdrm
        pkgs.zlib
        pkgs.zstd
        pkgs.libxml2
        pkgs.ncurses
        pkgs.libelf
      ];

      # Optional standalone HIP engine. If gpuarch is null, CMake chooses its default.
      # This builds target `strata`; setup.sh separately builds `strata-inkling`.
      engine =
        {
          gpuarch ? null,
        }:
        pkgs.runCommand "strata-engine-hip"
          {
            nativeBuildInputs = [
              pkgs.cmake
              pkgs.ninja
              pkgs.gcc
              rocm.hipcc
              rocm.rocminfo
            ];
          }
          ''
            export ROCM_PATH=${rocmRoot}
            export HIP_PATH=${rocmRoot}
            export CMAKE_PREFIX_PATH=${rocmRoot}''${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}
            export LD_LIBRARY_PATH=${runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

            cmake -S ${self}/engine -B build \
              -DCMAKE_BUILD_TYPE=Release \
              -DSTRATA_ENABLE_HIP=ON \
              -DSTRATA_ENABLE_CUDA=OFF \
              -DCMAKE_HIP_COMPILER=${rocmRoot}/llvm/bin/clang++ \
              -DCMAKE_HIP_COMPILER_ROCM_ROOT=${rocmRoot} \
              -DCMAKE_PREFIX_PATH=${rocmRoot} \
              ${lib.optionalString (gpuarch != null) "-DCMAKE_HIP_ARCHITECTURES=${gpuarch}"}

            cmake --build build --target strata --parallel
            install -Dm 755 build/strata $out/bin/strata-engine
          '';

      # Translate setup options into CLI flags. gpuarch is handled separately as
      # an environment variable; it is not a setup.sh CLI flag.
      strataFlags =
        flags:
        lib.concatStringsSep " " (
          lib.filter (s: s != "") [
            (lib.optionalString ((flags.family or null) != null) "--family ${flags.family or ""}")
            (lib.optionalString ((flags.model or null) != null) "--model ${flags.model or ""}")
            (lib.optionalString ((flags.context or null) != null) "--context ${toString (flags.context or 0)}")
            (lib.optionalString ((flags.vision or null) != null) "--vision ${flags.vision or ""}")
            (lib.optionalString ((flags.mtp or null) != null) "--mtp ${flags.mtp or ""}")
            (lib.optionalString ((flags.dataDir or null) != null) "--data-dir ${flags.dataDir or ""}")
            (lib.optionalString (
              (flags.parallel or null) != null
            ) "--parallel ${toString (flags.parallel or 0)}")
            (lib.optionalString ((flags.port or null) != null) "--port ${toString (flags.port or 0)}")
            (lib.optionalString ((flags.host or null) != null) "--host ${flags.host or ""}")
            (lib.optionalString ((flags.backend or null) != null) "--backend ${flags.backend or ""}")
            (lib.optionalString ((flags.gpu or null) != null) "--gpu ${toString (flags.gpu or 0)}")
            (lib.optionalString (flags.yes or false) "--yes")
            (lib.optionalString (flags.build or false) "--build")
          ]
        );

      # Extra engine arguments (flags.extraArgs) are shell-quoted for the wrapper.
      extraArgsShell =
        flags:
        lib.escapeShellArgs (flags.extraArgs or []);

      # Emit an architecture override only when gpuarch is set.
      gpuArchEnv =
        flags:
        lib.optionalString (
          (flags.gpuarch or null) != null
        ) "export STRATA_HIP_ARCHS=${lib.escapeShellArg flags.gpuarch}";

      # `strata` = setup.sh, ready to run. Takes a config of setup.sh flag values,
      # plus optional gpuarch. The wrapper copies the source to a writable directory.
      strata =
        flags:
        pkgs.writeShellScriptBin "strata" ''
          export PATH=${pkgs.uv}/bin:${pkgs.python3}/bin:${pkgs.cmake}/bin:${pkgs.ninja}/bin:$PATH
          export STRATA_UV=1
          export ROCM_PATH=${rocmRoot}
          export HIP_PATH=${rocmRoot}
          export CMAKE_PREFIX_PATH=${rocmRoot}''${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}
          export LD_LIBRARY_PATH=${runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
          ${gpuArchEnv flags}

          # Copy source to a writable directory; setup.sh writes its .venv there.
          dst="$HOME/.local/share/strata"
          mkdir -p "$dst"
          chmod -R u+w "$dst"
          cp ${self}/setup.sh "$dst/setup.sh"
          cp -r ${self}/terminal "$dst/terminal"
          cp -r ${self}/tools "$dst/tools"
          cp -r ${self}/engine "$dst/engine"
          chmod -R u+w "$dst"

          run_setup() { "$dst/setup.sh" ${strataFlags flags} "$@"; }

          # Extra engine arguments (flags.extraArgs) are not setup.sh flags: they go
          # into the run config's "user_args", which Strata applies over its own
          # generated args at every start and carries over on every setup run
          # (strata_control/user_args.py). Setup writes the config itself, so with
          # extra args setup first runs with --no-start (install + write the config),
          # the list is patched in, and setup runs again to start the server. The run
          # config is found by the model name inside it, newest-modified as fallback.
          if [ -n "${extraArgsShell flags}" ]; then
            run_setup --no-start || exit 1
            patch=$(mktemp)
            cat > "$patch" <<'PY'
          import glob, json, os, sys

          folder, model, *extra = sys.argv[1:]
          model = model.lower()
          match = None
          newest, newest_mtime = None, -1.0
          for p in glob.glob(os.path.join(folder, "strata-*.json")):
              try:
                  with open(p, encoding="utf-8") as f:
                      text = f.read()
              except OSError:
                  continue
              if model in text.lower() and match is None:
                  match = p
              m = os.path.getmtime(p)
              if m > newest_mtime:
                  newest, newest_mtime = p, m
          path = match or newest
          if not path:
              sys.exit("strata: no run config under " + folder + " to apply extra args")
          with open(path, encoding="utf-8") as f:
              cfg = json.load(f)
          cfg["user_args"] = extra
          with open(path, "w", encoding="utf-8") as f:
              json.dump(cfg, f, indent=1, ensure_ascii=False)
              f.write("\n")
          print(path)
          PY
            cfg=$(python3 "$patch" "''${dst}/terminal" ${lib.escapeShellArg (flags.model or "")} ${extraArgsShell flags}) || exit 1
            rm -f "$patch"
            echo "strata: engine args pinned in $cfg"
          fi
          # Not "exec": run_setup is a shell function, which exec cannot run.
          run_setup "$@"
        '';

      # Default wrapper configuration.
      defaultStrata = strata {
        family = "qwen";
        model = "Q2_0";
        context = 32768;
        vision = "no";
        mtp = "auto";
        dataDir = "$HOME/.local/share/strata-data";
        parallel = 1;
        port = 8080;
        host = "127.0.0.1";
        backend = "hip";
        gpu = 0;
        gpuarch = null;
        yes = true;
        build = false;
      };

      # ROCm development shell. Set STRATA_HIP_ARCHS manually to override the detected archs.
      devShell = pkgs.mkShell {
        packages = [
          pkgs.cmake
          pkgs.ninja
          pkgs.gcc
          pkgs.git
          pkgs.pkg-config
          pkgs.python3
          pkgs.uv
          rocm.hipcc
          rocm.rocminfo
        ];

        shellHook = ''
          export ROCM_PATH=${rocmRoot}
          export HIP_PATH=${rocmRoot}
          export CMAKE_PREFIX_PATH=${rocmRoot}''${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}
          export LD_LIBRARY_PATH=${runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
        '';
      };
    in
    {
      packages.${system} = {
        default = defaultStrata;
        engine = engine { };
        strata = strata;
      };

      nixosModules.${system} = {
        strata-options = ./strata-options.nix;
      };

      devShells.${system} = {
        default = devShell;
      };
    };
}
