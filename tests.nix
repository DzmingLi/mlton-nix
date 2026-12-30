{ pkgs, lib }:
let
  base = lib.mkLibrary {
    inherit pkgs;
    name = "base";
    src = pkgs.writeTextDir "base.mlb" ''
      $(SML_LIB)/basis/basis.mlb
      generated.sml
    '';
    prepare = ''echo 'val message = "hello"' > generated.sml'';
  };
  wrapper = lib.mkLibrary {
    inherit pkgs;
    name = "wrapper";
    src = pkgs.writeTextDir "wrapper.mlb" "../base/base.mlb\n";
    deps = [ base ];
  };
  project = lib.mkProject (_: {
    name = "app";
    src = pkgs.writeTextDir "main.mlb" ''
      $(SMLPKG)/wrapper/wrapper.mlb
      main.sml
    '';
    prepare = ''echo 'val () = print message' > main.sml'';
    deps = [ base wrapper ];
    executables.hello.mlb = "main.mlb";
  });
  packages = project.packages.${pkgs.stdenv.hostPlatform.system};
  conflict = lib.mkLibrary {
    inherit pkgs;
    name = "base";
    src = pkgs.writeTextDir "base.mlb" "";
    deps = [ wrapper ];
  };
in
assert !(builtins.tryEval conflict.entries.base).success;
assert builtins.attrNames packages.default.entries == [ "app" "base" "wrapper" ];
{
  typecheck = lib.mkExecutable {
    inherit pkgs;
    package = packages.default;
    mlb = "main.mlb";
    checkOnly = true;
  };
  run = pkgs.runCommand "mlton-nix-test" { } ''
    test "$(${packages.hello}/bin/hello)" = hello
    touch "$out"
  '';
}
