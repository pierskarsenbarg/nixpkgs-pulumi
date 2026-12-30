{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  version,
  hashes,
}:

let
  platforms = {
    aarch64-darwin = "darwin-arm64";
    x86_64-darwin = "darwin-x64";
    aarch64-linux = "linux-arm64";
    x86_64-linux = "linux-x64";
  };
  system = stdenvNoCC.hostPlatform.system;
  platform = platforms.${system} or (throw "pulumi: unsupported system ${system}");
in
stdenvNoCC.mkDerivation {
  pname = "pulumi";
  inherit version;

  src = fetchurl {
    url = "https://github.com/pulumi/pulumi/releases/download/v${version}/pulumi-v${version}-${platform}.tar.gz";
    hash = hashes.${system};
  };

  sourceRoot = "pulumi";

  nativeBuildInputs = [ installShellFiles ];

  # Binaries are static Go; the scripts' `#!/usr/bin/env python` must find the project's own Python.
  dontPatchShebangs = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 -t $out/bin *
    runHook postInstall
  '';

  postInstall = lib.optionalString (stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform) ''
    for shell in bash zsh fish; do
      $out/bin/pulumi gen-completion $shell > pulumi.$shell
    done
    installShellCompletion pulumi.{bash,zsh,fish}
  '';

  meta = {
    description = "Pulumi CLI: infrastructure as code in any programming language";
    homepage = "https://www.pulumi.com";
    changelog = "https://github.com/pulumi/pulumi/releases/tag/v${version}";
    license = lib.licenses.asl20;
    mainProgram = "pulumi";
    platforms = lib.attrNames (lib.filterAttrs (s: _: hashes ? ${s}) platforms);
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
