{
  description = "Every Pulumi CLI release as its own Nix package (pulumi_3_x_y)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      # x86_64-darwin is left out because nixpkgs 26.11 dropped it; its hashes stay in versions.json for the overlay.
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      versions = lib.importJSON ./versions.json;
      latest = lib.last (lib.sort lib.versionOlder (lib.attrNames versions));
      attrName = v: "pulumi_" + lib.replaceStrings [ "." ] [ "_" ] v;

      mkPackages =
        pkgs:
        let
          byVersion = lib.mapAttrs' (
            version: hashes:
            lib.nameValuePair (attrName version) (
              pkgs.callPackage ./pkgs/pulumi.nix { inherit version hashes; }
            )
          ) versions;
          newest = byVersion.${attrName latest};
        in
        byVersion
        // {
          pulumi = newest;
          pulumi_3 = newest;
        };

      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      overlays.default = _final: prev: mkPackages prev;

      packages = forAllSystems (
        pkgs: mkPackages pkgs // { default = self.packages.${pkgs.stdenv.hostPlatform.system}.pulumi; }
      );

      formatter = forAllSystems (pkgs: pkgs.nixfmt);

      checks = forAllSystems (
        pkgs:
        {
          version = pkgs.runCommand "pulumi-version-check" { } ''
            out_version=$(${lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.pulumi} version)
            [ "$out_version" = "v${latest}" ] || { echo "got $out_version, want v${latest}"; exit 1; }
            touch $out
          '';
        }
        // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
          nixos = import ./tests/nixos.nix {
            inherit pkgs latest;
            overlay = self.overlays.default;
          };
        }
      );
    };
}
