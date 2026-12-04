{
  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    # NOTE(2026-12-04): Keep repo-hooks on its own nixpkgs. Its hk then matches the build on ryoppippi.cachix.org instead of compiling locally.
    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";
    treefmt-nix.url = "github:numtide/treefmt-nix";
  };

  outputs =
    inputs@{
      flake-parts,
      repo-hooks,
      treefmt-nix,
      ...
    }:
    let
      profile = builtins.fromJSON (builtins.readFile ./config.json);
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ repo-hooks.flakeModules.default ];

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      perSystem =
        { config, pkgs, ... }:
        let
          treefmtEval = treefmt-nix.lib.evalModule pkgs {
            projectRootFile = "flake.nix";
            programs = {
              nixfmt.enable = true;
              deadnix.enable = true;
              statix.enable = true;
            };
            settings.formatter.oxfmt = {
              command = "${pkgs.oxfmt}/bin/oxfmt";
              options = [ "--no-error-on-unmatched-pattern" ];
              includes = [ "*" ];
            };
          };
          treefmt = pkgs.lib.getExe treefmtEval.config.build.wrapper;

          opener =
            if pkgs.stdenv.isDarwin then "/usr/bin/open" else "${pkgs.lib.getExe' pkgs.xdg-utils "xdg-open"}";
        in
        {
          packages.default = pkgs.writeShellScriptBin profile.name ''
            ${opener} "${profile.url}"
          '';

          formatter = treefmtEval.config.build.wrapper;

          repo-hooks = {
            check.enable = false;
            settings.hooks.pre-commit = {
              fix = true;
              stash = "git";
              steps.treefmt = {
                glob = "**/*";
                check = "${treefmt} --fail-on-change --no-cache {{files}}";
                fix = "${treefmt} {{files}}";
              };
            };
          };

          devShells.default = pkgs.mkShellNoCC {
            packages = [
              pkgs.nodejs_24
              pkgs.pnpm
              config.repo-hooks.runner
            ];
            inherit (config.repo-hooks) shellHook;
          };
        };
    };
}
