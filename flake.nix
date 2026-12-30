{
  description = "Nix flake helpers for Standard ML libraries and MLton programs";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let lib = import ./lib.nix { inherit nixpkgs; };
    in {
      inherit lib;
      checks = nixpkgs.lib.genAttrs lib.systems (system:
        import ./tests.nix { inherit lib; pkgs = nixpkgs.legacyPackages.${system}; });
    };
}
