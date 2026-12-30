# nixpkgs-pulumi

Every Pulumi CLI release as its own Nix package, named like nixpkgs' `nodejs_24`:

| Attribute | What it is |
| --- | --- |
| `pulumi_3_284_0` | Exactly v3.284.0 (one per release in [`versions.json`](versions.json)) |
| `pulumi`, `pulumi_3`, `default` | The newest tracked release |

Packages wrap the official release tarballs (the CLI plus its bundled language hosts) for `aarch64-darwin`, `aarch64-linux` and `x86_64-linux`. Intel Macs (`x86_64-darwin`) work only through the overlay on nixpkgs 26.05 or older, because nixpkgs 26.11 dropped that platform. An hourly workflow adds new releases.

## Usage

### Flake input (nix-darwin, NixOS, home-manager)

```nix
inputs.nixpkgs-pulumi.url = "github:pierskarsenbarg/nixpkgs-pulumi";
inputs.nixpkgs-pulumi.inputs.nixpkgs.follows = "nixpkgs";
```

Either use the overlay, which adds every attribute to `pkgs` (and replaces nixpkgs' own `pulumi`):

```nix
nixpkgs.overlays = [ inputs.nixpkgs-pulumi.overlays.default ];
environment.systemPackages = [ pkgs.pulumi_3_284_0 ];   # or home.packages
```

or reference a package directly:

```nix
inputs.nixpkgs-pulumi.packages.${pkgs.stdenv.hostPlatform.system}.pulumi_3_284_0
```

### devenv

```yaml
# devenv.yaml
inputs:
  nixpkgs-pulumi:
    url: github:pierskarsenbarg/nixpkgs-pulumi
    inputs:
      nixpkgs:
        follows: nixpkgs
```

```nix
# devenv.nix
{ pkgs, inputs, ... }:
{
  packages = [ inputs.nixpkgs-pulumi.packages.${pkgs.stdenv.hostPlatform.system}.pulumi_3_284_0 ];
}
```

### One-off

```sh
nix run github:pierskarsenbarg/nixpkgs-pulumi#pulumi_3_284_0 -- version
```

### NixOS note

The bundled binaries are static, so they run on NixOS as-is. Plugins that Pulumi downloads at runtime into `~/.pulumi/plugins` (providers, the yaml/java hosts) aren't managed by Nix. They're almost always static Go binaries too, but if one fails to start, enable `programs.nix-ld.enable = true;`.

## Maintenance

```sh
task update                        # add new releases to versions.json
task update -- --since 2025-12-30  # backfill from a date
task fmt
task check                         # lints, same as CI
nix flake check                    # evaluates every system; builds this system's checks
```

The updater reads each release's `pulumi-<version>-checksums.txt`, so it never downloads a tarball.

### Hourly update workflow

`.github/workflows/update.yml` opens (or refreshes) one PR from `update/pulumi-versions`. It needs:

- The `NIXPKGS_PULUMI_TOKEN` secret: a fine-grained PAT with Contents and Pull requests read/write on this repo. A PR opened with the default `GITHUB_TOKEN` doesn't trigger the Check workflow, so the PR would never get checked.
