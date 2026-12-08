{
  description = "Strata: the HIP engine build, and setup.sh exposed as the `strata` bin";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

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
      runtimeLibraries = pkgs.lib.makeLibraryPath [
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

      # The engine build: cmake + ninja + the HIP toolchain, target `strata` (src/program/generate.cpp),
      # same flags as devenv.nix's scripts.build-hip (Release, STRATA_ENABLE_HIP=ON, CUDA off, gfx1030).
      engine = pkgs.runCommand "strata-engine-hip" {
        nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.gcc rocm.hipcc rocm.rocminfo ];
      } ''
        export ROCM_PATH=${rocmRoot}
        export HIP_PATH=${rocmRoot}
        export CMAKE_PREFIX_PATH=${rocmRoot}''${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}
        export LD_LIBRARY_PATH=${runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
        export STRATA_HIP_ARCH="''${STRATA_HIP_ARCH:-gfx1030}"

        cmake -S ${self}/engine -B build \
          -DCMAKE_BUILD_TYPE=Release \
          -DSTRATA_ENABLE_HIP=ON \
          -DSTRATA_ENABLE_CUDA=OFF \
          -DCMAKE_HIP_COMPILER=${rocmRoot}/llvm/bin/clang++ \
          -DCMAKE_HIP_COMPILER_ROCM_ROOT=${rocmRoot} \
          -DCMAKE_PREFIX_PATH=${rocmRoot} \
          -DCMAKE_HIP_ARCHITECTURES=$STRATA_HIP_ARCH

        cmake --build build --target strata --parallel
        install -Dm 755 build/strata $out/bin/strata-engine
      '';

      # Translate a config of setup.sh flags (an attrset of values, not flag strings)
      # into the CLI flags setup.py expects. Empty/null values are dropped.
      lib = nixpkgs.lib;
      strataFlags = flags: lib.concatStringsSep " " (lib.filter (s: s != "") [
        (lib.optionalString ((flags.family or null) != null) "--family ${flags.family or ""}")
        (lib.optionalString ((flags.model or null) != null) "--model ${flags.model or ""}")
        (lib.optionalString ((flags.context or null) != null) "--context ${toString (flags.context or 0)}")
        (lib.optionalString ((flags.vision or null) != null) "--vision ${flags.vision or ""}")
        (lib.optionalString ((flags.mtp or null) != null) "--mtp ${flags.mtp or ""}")
        (lib.optionalString ((flags.dataDir or null) != null) "--data-dir ${flags.dataDir or ""}")
        (lib.optionalString ((flags.parallel or null) != null) "--parallel ${toString (flags.parallel or 0)}")
        (lib.optionalString ((flags.port or null) != null) "--port ${toString (flags.port or 0)}")
        (lib.optionalString ((flags.host or null) != null) "--host ${flags.host or ""}")
        (lib.optionalString ((flags.backend or null) != null) "--backend ${flags.backend or ""}")
        (lib.optionalString ((flags.gpu or null) != null) "--gpu ${toString (flags.gpu or 0)}")
        (lib.optionalString (flags.yes or false) "--yes")
        (lib.optionalString (flags.build or false) "--build")
      ]);

      # `strata` = setup.sh, ready to run. Takes a config of setup.sh flag values as an attrset:
      # family, model, context (int), vision (yes|no|gpu|cpu|none), mtp, dataDir, parallel,
      # port, host, backend, gpu, yes. The flags are baked into the wrapper
      # script so `strata` runs with those defaults.
      #
      # ${self} is the read-only store source copy, and setup.sh writes .venv into its own
      # directory (cd "$(dirname "$0")" then terminal/.venv), so it cannot run there. The parts
      # setup.py reads -- setup.sh, terminal/ (setup.py + requirements), tools/ (strata_control)
      # and engine/ (for --build) -- are copied into a writable directory under the user's home,
      # fresh each run to match this flake's source; any .venv already there is kept (the source
      # tree has none, cp leaves it alone), so later runs reuse it. Data/ (the downloaded models)
      # is not needed: setup.sh downloads them itself.
      strata = flags: pkgs.writeShellScriptBin "strata" ''
        export PATH=${pkgs.uv}/bin:${pkgs.python3}/bin:${pkgs.cmake}/bin:${pkgs.ninja}/bin:$PATH
        export STRATA_UV=1
        export ROCM_PATH=${rocmRoot}
        export HIP_PATH=${rocmRoot}
        export CMAKE_PREFIX_PATH=${rocmRoot}''${CMAKE_PREFIX_PATH:+:$CMAKE_PREFIX_PATH}
        export LD_LIBRARY_PATH=${runtimeLibraries}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
        export STRATA_HIP_ARCH="''${STRATA_HIP_ARCH:-gfx1030}"
        # A writable copy of the checkout under the user's home; setup.sh writes .venv there.
        # ${self} is the read-only store source, and cp preserves its read-only perms, so the
        # copy dir must be opened for the owner before cp (an existing dir from a previous run
        # is read-only and cp cannot write into it), and again after cp (the files cp brings
        # over are read-only). Any .venv already there is kept (the source tree has none).
        dst="$HOME/.local/share/strata"
        mkdir -p "$dst"
        chmod -R u+w "$dst"
        cp ${self}/setup.sh "$dst/setup.sh"
        cp -r ${self}/terminal "$dst/terminal"
        cp -r ${self}/tools "$dst/tools"
        cp -r ${self}/engine "$dst/engine"
        chmod -R u+w "$dst"
        exec "$dst/setup.sh" ${strataFlags flags} "$@"
      '';

      # Default package: the wrapper already called with the recommended defaults (qwen Q2_0,
      # 32k, vision off, mtp auto, hip, gpu 0, port 8080, host 127.0.0.1, --yes). Drop this
      # straight into environment.systemPackages -- no flag strings needed on the config side.
      # The config knobs (programs.strata) are read by strata-options.nix and re-called here.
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
        yes = true;
        build = false;
      };

      # The shell devenv.nix already gives: the build items and the ROCm environment.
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
          export STRATA_HIP_ARCH="''${STRATA_HIP_ARCH:-gfx1030}"
        '';
      };
    in
    {
      packages.${system} = {
        default = defaultStrata;          # setup.sh as the `strata` bin, recommended defaults baked in
        engine = engine;                  # the compiled HIP engine (strata-engine)
        strata = strata;                  # the function: pass a config of flags
      };
      nixosModules.${system} = {
        strata-options = ./strata-options.nix;   # the config knobs module (programs.strata)
      };
      devShells.${system} = {
        default = devShell;
      };
    };
}