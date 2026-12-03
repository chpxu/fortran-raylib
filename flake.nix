{
  description = "fortran-raylib: Fortran 2018 bindings for raylib";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    fortran-raylib-src = {
      url = "github:interkosmos/fortran-raylib";
      flake = false;
    };
  };

  outputs = inputs@{ self, flake-parts, fortran-raylib-src, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      perSystem = { pkgs, lib, system, ... }:
        let
          version = "unstable-${fortran-raylib-src.shortRev or "dirty"}";

          # Example targets from the Makefile's `examples` rule.
          exampleNames = [
            "bunny" "camera" "camera3d" "castle" "collision" "cubes" "explosion"
            "flags" "font" "geometric" "julia" "keys" "log" "map" "maze" "mesh"
            "plane" "shapes" "ship" "skybox" "window"
          ];

          # Libraries raylib/GLFW load at runtime on Linux.
          runtimeLibs = with pkgs; [
            libGL
            xorg.libX11
            xorg.libXcursor
            xorg.libXi
            xorg.libXinerama
            xorg.libXrandr
          ];

          mkLib = { compiler, fc }:
            pkgs.stdenv.mkDerivation {
              pname = "fortran-raylib";
              inherit version;
              src = fortran-raylib-src;

              nativeBuildInputs = [ compiler ];

              makeFlags = [ "FC=${fc}" ];
              installFlags = [ "PREFIX=${placeholder "out"}" ];

              # `make install` puts libfortran-raylib.a in $out/lib and
              # the .mod files in $out/include/libfortran-raylib.

              meta = {
                description = "Fortran 2018 interface bindings to raylib";
                homepage = "https://github.com/interkosmos/fortran-raylib";
                license = lib.licenses.isc; # verify against the repo's LICENSE
                platforms = lib.platforms.unix;
              };
            };

          mkExamples = { compiler, fc }:
            pkgs.stdenv.mkDerivation {
              pname = "fortran-raylib-examples";
              inherit version;
              src = fortran-raylib-src;

              nativeBuildInputs = [ compiler pkgs.makeWrapper ];
              buildInputs = [ pkgs.raylib pkgs.glfw pkgs.libGL ];

              makeFlags = [
                "FC=${fc}"
                "LDFLAGS=" # drop the hardcoded -L/usr/local/lib
              ];
              buildFlags = [ "examples" ];

              installPhase = ''
                runHook preInstall

                share=$out/share/fortran-raylib
                mkdir -p $out/bin $out/libexec $share
                cp -r examples $share/

                for ex in ${lib.escapeShellArgs exampleNames}; do
                  install -m755 "$ex" $out/libexec/"$ex"
                  # Run from the examples dir so relative asset paths resolve.
                  makeWrapper $out/libexec/"$ex" $out/bin/fortran-raylib-"$ex" \
                    --chdir $share/examples \
                    --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs}:/run/opengl-driver/lib
                done

                runHook postInstall
              '';

              meta = {
                description = "Example programs for fortran-raylib";
                homepage = "https://github.com/interkosmos/fortran-raylib";
                license = lib.licenses.isc;
                platforms = lib.platforms.linux;
              };
            };

          gfortranCfg = { compiler = pkgs.gfortran15; fc = "gfortran"; };
          flangCfg = { compiler = pkgs.llvmPackages_21.flang; fc = "flang"; };
        in
        {
          _module.args.pkgs = inputs.nixpkgs.legacyPackages.${system};

          packages = {
            default = mkLib gfortranCfg;
            examples = mkExamples gfortranCfg;

            # Optional; needs a nixpkgs revision with a working flang 21.
            flang = mkLib flangCfg;
            examples-flang = mkExamples flangCfg;
          };

          devShells.default = pkgs.mkShell {
            packages = [
              pkgs.gfortran15
              pkgs.gnumake
              pkgs.raylib
              pkgs.glfw
              pkgs.libGL
            ];
            LD_LIBRARY_PATH = lib.makeLibraryPath runtimeLibs;
          };
        };

      flake.overlays.default = final: prev: {
        fortran-raylib = self.packages.${final.stdenv.hostPlatform.system}.default;
        fortran-raylib-examples = self.packages.${final.stdenv.hostPlatform.system}.examples;
      };
    };
}
