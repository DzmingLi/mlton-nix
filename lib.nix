{ nixpkgs }:
let
  inherit (nixpkgs) lib;
  systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
  validName = name: builtins.match "[a-zA-Z0-9][a-zA-Z0-9._+-]*" name != null;

  smlSources = { root, extra ? [ ], exclude ? [ ] }:
    lib.fileset.toSource {
      inherit root;
      fileset = lib.fileset.fileFilter (file:
        !(builtins.elem file.name exclude) && (
          builtins.elem file.name extra || lib.any file.hasExt [ "sml" "sig" "fun" "mlb" ]
        )
      ) root;
    };

  # MLton resolves relative MLB imports in a single directory namespace.
  merge = name: sources:
    let unique = lib.unique (map (src: "${src}") sources);
    in if builtins.length unique == 1 then builtins.head unique
       else throw "mlton-nix: conflicting sources for ${name}: ${lib.concatStringsSep ", " unique}";

  mkLibrary = { pkgs, name, src, deps ? [ ], extraSources ? { },
                nativeBuildInputs ? [ ], prepare ? "" }:
    let
      source = if builtins.isPath src then lib.cleanSource src else src;
      prepared = if prepare == "" then source else
        pkgs.runCommand "${name}-sources" { inherit nativeBuildInputs; } ''
          mkdir "$out"
          cp -R ${source}/. "$out/"
          chmod -R u+w "$out"
          cd "$out"
          ${prepare}
        '';
      entries = lib.zipAttrsWith merge
        ([ { ${name} = prepared; } extraSources ] ++ map (dep: dep.entries) deps);
    in
    assert lib.assertMsg (lib.all validName (builtins.attrNames entries))
      "mlton-nix: expected package names, not paths";
    pkgs.linkFarm name entries;

  mkExecutable = { pkgs, package, mlb, name ? package.name, flags ? [ ],
                   checkOnly ? false, mlton ? pkgs.mlton }:
    assert lib.assertMsg (validName name) "mlton-nix: invalid output name: ${name}";
    pkgs.runCommand (name + lib.optionalString checkOnly "-check") { } ''
      mkdir -p "$out/bin"
      ${mlton}/bin/mlton -mlb-path-var "SMLPKG ${package}" \
        ${lib.escapeShellArgs flags} \
        ${if checkOnly then "-stop tc" else "-output $out/bin/${name}"} \
        ${lib.escapeShellArg "${package}/${package.name}/${mlb}"}
    '';

  # Keep the toolchain and platform choices in one place for small library flakes.
  mkProject = configure:
    let
      project = lib.genAttrs systems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          spec = configure { inherit pkgs system; };
          package = mkLibrary ((removeAttrs spec [ "executables" "devTools" ]) // { inherit pkgs; });
          executables = lib.mapAttrs (key: opts:
            mkExecutable ({ name = if key == "default" then package.name else key; }
              // opts // { inherit pkgs package; })
          ) (spec.executables or { });
        in {
          packages = { default = package; } // executables;
          checks = executables;
          devShells.default = pkgs.mkShell {
            packages = [ pkgs.mlton ] ++ (spec.nativeBuildInputs or [ ]) ++ (spec.devTools or [ ]);
          };
        });
    in {
      packages = lib.mapAttrs (_: p: p.packages) project;
      checks = lib.mapAttrs (_: p: p.checks) project;
      devShells = lib.mapAttrs (_: p: p.devShells) project;
    };
in { inherit systems smlSources mkLibrary mkExecutable mkProject; }
