{
  pkgs,
  overlay,
  latest,
}:

pkgs.testers.runNixOSTest {
  name = "pulumi-nixos";
  node.pkgsReadOnly = false;

  nodes.machine =
    { pkgs, ... }:
    {
      nixpkgs.overlays = [ overlay ];
      environment.systemPackages = [ pkgs.pulumi ];
    };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    version = machine.succeed("pulumi version").strip()
    assert version == "v${latest}", f"got {version}"

    bindir = machine.succeed("dirname $(readlink -f $(command -v pulumi))").strip()
    for name in machine.succeed(f"ls {bindir}").split():
        path = f"{bindir}/{name}"
        if machine.succeed(f"head -c2 {path}") == "#!":
            interpreter = machine.succeed(f"head -1 {path} | cut -c3- | cut -d' ' -f1").strip()
            machine.succeed(f"test -x {interpreter}")
        else:
            # 126/127 mean the kernel or loader couldn't run it at all.
            machine.succeed(f"{path} -h >/dev/null 2>&1; rc=$?; [ $rc -ne 126 ] && [ $rc -ne 127 ]")
  '';
}
