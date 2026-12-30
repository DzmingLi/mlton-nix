# mlton-nix

Nix flake helpers for Standard ML libraries and MLton programs. Flake inputs and
`flake.lock` select the sources. The original `.mlb` files control imports,
visibility and compilation order. Libraries are source trees, not object files:
MLton optimizes the complete program at the executable boundary.

## Build an application

This flake uses [sml-html](https://github.com/DzmingLi/sml-html) and its
transitive Calendar dependency. It shares the library's MLton toolchain.

```nix
{
  inputs.html.url = "github:DzmingLi/sml-html";
  inputs.mlton-nix.follows = "html/mlton-nix";

  outputs = { mlton-nix, html, ... }:
    mlton-nix.lib.mkProject ({ system, ... }: {
      name = "page";
      src = mlton-nix.lib.smlSources { root = ./.; };
      deps = [ html.packages.${system}.default ];
      executables.default.mlb = "main.mlb";
    });
}
```

`main.mlb`:

```sml
$(SML_LIB)/basis/basis.mlb
$(SMLPKG)/sml-html/html-lib.mlb
main.sml
```

`main.sml`:

```sml
val p : HTML.default_flow = HTML.P (HTMLAttrs.noAttrs, [HTML.TEXT "A & B"])
val () = print (HTMLPrint.render p ^ "\n")
```

Track the three files in Git, then run `nix run`. Commit `flake.lock` to pin
the dependency graph. To try local HTML changes, run
`nix run --override-input html ../sml-html`.

## Publish a library

```nix
{
  inputs.mlton-nix.url = "github:DzmingLi/mlton-nix";
  outputs = { mlton-nix, ... }:
    mlton-nix.lib.mkProject (_: {
      name = "my-library";
      src = mlton-nix.lib.smlSources { root = ./.; };
      executables.example.mlb = "example.mlb";
    });
}
```

- `nix build` prepares `result/my-library/` and its sibling dependencies.
- `nix run .#example` builds and runs the example.
- `nix flake check` builds all declared executables; it does not run them.
- `nix develop` provides MLton and any declared development or generator tools.

See [sml-html](https://github.com/DzmingLi/sml-html/blob/main/flake.nix) for
parser generation and [sml-microformats2](https://github.com/DzmingLi/sml-microformats2/blob/main/flake.nix)
for a library consuming another library.

## Interfaces

- `lib.mkProject ({ pkgs, system }: { ... })` supplies `pkgs` to the builders
  below. The configuration takes library options, `devTools` and an
  `executables` attribute set. An `executables.default` replaces the default
  source package with a runnable program. Override `mlton-nix/nixpkgs` to
  change the shared toolchain.
- `lib.smlSources { root, extra ? [], exclude ? [] }` selects `.sml`, `.sig`,
  `.fun` and `.mlb` files recursively, plus or minus specified basenames.
- `lib.mkLibrary { pkgs, name, src, deps ? [], extraSources ? {}, prepare ? "", nativeBuildInputs ? [] }`
  builds a directory of symlinks. `deps` contains library derivations.
  `extraSources` maps package names to raw source directories, including
  non-flake inputs. `prepare` runs in a writable copy before linking. Identical
  transitive dependencies share one directory; conflicting sources for the
  same name are rejected.
- `lib.mkExecutable { pkgs, package, mlb, name, flags ? [], checkOnly ? false, mlton ? pkgs.mlton }`
  compiles an entry relative to the package directory. The name defaults to
  `package.name`. MLton receives `SMLPKG` pointing at the whole source tree;
  sibling paths like `../sml-html/html-lib.mlb` work as well. `checkOnly`
  stops after type checking.
