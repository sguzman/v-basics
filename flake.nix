{
  description = "V language playground and self-contained RSCode IDE profile";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      rscode = import ./packages/rscode.nix { inherit pkgs; };
      vls = import ./packages/vls.nix { inherit pkgs; vlang = pkgs.vlang; };
      vEditor = import ./profiles/rscode/v.nix { inherit pkgs rscode vls; };
      taplo = pkgs.taplo.override { withLsp = true; };
      exaCompat = pkgs.writeShellScriptBin "exa" ''
        exec ${pkgs.eza}/bin/eza "$@"
      '';

      devTools = with pkgs; [
        vlang
        vls
        gcc
        gdb
        pkg-config
        nixd
        alejandra
        taplo
        jq
        git
        fish
        starship
        mcfly
        mcfly-fzf
        fzf
        zoxide
        fd
        eza
        exaCompat
        nix-output-monitor
      ];
    in {
      packages.${system} = {
        inherit rscode vls;
        rscode-v = vEditor.launcher;
        default = vEditor.launcher;
      };

      checks.${system}.rscode-v = vEditor.check;

      apps.${system} = {
        rscode-v = {
          type = "app";
          program = "${vEditor.launcher}/bin/rscode-v";
        };
        rscode = {
          type = "app";
          program = "${vEditor.launcher}/bin/rscode-v";
        };
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = devTools;
        shellHook = ''
          export MCFLY_FUZZY=2
          export MCFLY_KEY_SCHEME=vim
          if [[ $- == *i* ]]; then
            echo "V playground ready ($(v version))"
            exec ${pkgs.fish}/bin/fish -i
          fi
        '';
      };
    };
}
