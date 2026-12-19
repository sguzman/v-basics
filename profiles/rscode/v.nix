# RSCode V language profile. Self-contained and reusable for any V project.
{ pkgs, rscode, vls }:
let
  inherit (pkgs) lib;
  locked = builtins.fromJSON (builtins.readFile ./open-vsx.json);
  # Universal VSIX hashes sourced from nix-community/nix-vscode-extensions'
  # data/cache/open-vsx-latest.json. Keep the URL spelling from that index.
  fromOpenVSX = entry:
    pkgs.vscode-utils.buildVscodeMarketplaceExtension {
      mktplcRef = {
        inherit (entry) publisher name version;
      };
      vsix = pkgs.fetchurl {
        url = "https://open-vsx.org/api/${entry.publisher}/${entry.name}/${entry.version}/file/${entry.publisher}.${entry.name}-${entry.version}.vsix";
        inherit (entry) hash;
      };
    };
  taplo = pkgs.taplo.override { withLsp = true; };
  ext = pkgs.vscode-extensions;
  # The launcher uses an immutable extension directory, so include local commands here.
  localShortcuts = pkgs.runCommand "vscode-extension-local-tools-rscode-shortcuts-0.2.0" {
    passthru = {
      version = "0.2.0";
      vscodeExtPublisher = "local-tools";
      vscodeExtName = "rscode-shortcuts";
      vscodeExtUniqueId = "local-tools.rscode-shortcuts";
    };
  } ''
    target="$out/share/vscode/extensions/local-tools.rscode-shortcuts"
    mkdir -p "$target"
    cp ${./shortcuts/package.json} "$target/package.json"
    cp ${./shortcuts/extension.js} "$target/extension.js"
  '';
  extensions = [
    localShortcuts
    ext.kamadorueda.alejandra
    (fromOpenVSX locked."formulahendry.code-runner")
    (fromOpenVSX locked."bbenoist.nix")
    (fromOpenVSX locked."jnoortheen.nix-ide")
    ext.vscode-icons-team.vscode-icons
    (fromOpenVSX locked."tamasfe.even-better-toml")
    (fromOpenVSX locked."eamodio.gitlens")
    (fromOpenVSX locked."usernamehw.errorlens")
    ext.vlanguage.vscode-vlang
    ext.vadimcn.vscode-lldb
  ];
  extensionCount = builtins.length extensions;
  extensionDir = pkgs.runCommand "rscode-v-extensions" { } ''
    mkdir -p "$out"
    ${lib.concatMapStringsSep "\n" (extension: ''
      ln -s "${extension}/share/vscode/extensions/${extension.vscodeExtUniqueId}" "$out/${extension.vscodeExtUniqueId}"
    '') extensions}
    cp ${pkgs.writeText "rscode-v-extensions.json" (pkgs.vscode-utils.toExtensionJson extensions)} "$out/extensions.json"
  '';
  settings = pkgs.writeText "rscode-v-settings.json" (builtins.toJSON {
    "workbench.iconTheme" = "vscode-icons";
    "editor.minimap.enabled" = false;
    "editor.inlayHints.enabled" = "on";
    "editor.mouseWheelZoom" = true;
    "extensions.autoUpdate" = false;
    "extensions.autoCheckUpdates" = false;
    "evenBetterToml.taplo.bundled" = false;
    "evenBetterToml.taplo.path" = "${taplo}/bin/taplo";
    "[toml]" = {
      "editor.defaultFormatter" = "tamasfe.even-better-toml";
      "editor.formatOnSave" = true;
    };
    "nix.enableLanguageServer" = true;
    "nix.serverPath" = "${pkgs.nixd}/bin/nixd";
    # The host's default shell may not exist inside the isolated profile.
    # Pin the integrated terminal and shell tasks to a shell shipped here.
    "terminal.integrated.profiles.linux" = {
      "Nix Bash" = {
        path = "${pkgs.bashInteractive}/bin/bash";
        args = [ "--noprofile" "--norc" ];
      };
    };
    "terminal.integrated.defaultProfile.linux" = "Nix Bash";
    "alejandra.program" = "${pkgs.alejandra}/bin/alejandra";
    "v.executablePath" = "${pkgs.vlang}/bin/v";
    "v.vls.enable" = true;
    "v.vls.command" = "${vls}/bin/vls";
    "v.vls.diagnostics" = true;
    "v.vls.inlayHints.enabled" = true;
    "v.vls.coverage.enabled" = true;
    "code-runner.executorMap" = {
      # Run the whole module directory so sibling .v files are included.
      "v" = "${pkgs.vlang}/bin/v run $dir";
    };
    "[v]" = {
      "editor.defaultFormatter" = "vlanguage.vscode-vlang";
      "editor.formatOnSave" = true;
      "editor.insertSpaces" = false;
      "editor.tabSize" = 4;
    };
  });
  launcher = pkgs.writeShellApplication {
    name = "rscode-v";
    runtimeInputs = [
      pkgs.bashInteractive
      pkgs.coreutils
      pkgs.jq
      pkgs.util-linux
      pkgs.python3
      pkgs.vlang
      vls
      pkgs.gcc
      pkgs.gdb
      pkgs.pkg-config
      taplo
      pkgs.alejandra
      pkgs.nixd
    ];
    text = ''
      state="''${XDG_STATE_HOME:-$HOME/.local/state}/rscode/v"
      mkdir -p "$state/User"
      state="$(realpath "$state")"
      target="$state/User/settings.json"
      # Preserve user files. Only replace links previously managed by Nix.
      if [[ -L "$target" ]]; then
        case "$(readlink "$target")" in
          /nix/store/*) ;;
          *) echo "Refusing to replace non-Nix settings link: $target" >&2; exit 1 ;;
        esac
      elif [[ -e "$target" ]]; then
        echo "Refusing to replace existing settings: $target" >&2
        exit 1
      fi
      ln -sfnT ${settings} "$target"
      ${pkgs.python3}/bin/python3 ${./trust_project.py} "$state" ${rscode.version} "$@"
      # Launch the GUI directly so startup failures remain visible.
      exec > >(${pkgs.coreutils}/bin/tee -a "$state/launcher.log") 2>&1
      echo "Starting RSCode V profile at $state"
      # shellcheck disable=SC1091
      source ${./nvidia-wrapper.sh}
      gpu="''${RSCODE_GPU_WRAPPER:-auto}"
      if [[ "$gpu" == auto ]]; then
        if command -v nvidia-smi >/dev/null; then gpu=nvidia; else gpu=none; fi
      fi
      editor="${rscode}/lib/rscode/rscode"
      # Reuse the shared graphics cache across RSCode profiles so NVIDIA utilities
      # are downloaded and wrapped at most once per driver version.
      cache="''${XDG_STATE_HOME:-$HOME/.local/state}/rscode/graphics"
      case "$gpu" in
        nvidia)
          if ! command -v nvidia-smi >/dev/null; then
            echo "nvidia-smi was not found. Set RSCODE_GPU_WRAPPER=none or mesa if appropriate." >&2
            exit 1
          fi
          driver_output="$(nvidia-smi --query-gpu=driver_version --format=csv,noheader)"
          IFS= read -r version <<< "$driver_output"
          wrapper="$(prepare_nvidia_wrapper "$cache/nvidia" "$version" "${pkgs.jq}/bin/jq" "${pkgs.util-linux}/bin/flock")"
          egl_env=()
          if [[ -r /usr/share/glvnd/egl_vendor.d/50_mesa.json ]]; then
            egl_env+=( "__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json" )
          fi
          export RUST_BACKTRACE="''${RUST_BACKTRACE:-1}"
          exec "$wrapper/bin/nixVulkanNvidia-$version" ${pkgs.coreutils}/bin/env "''${egl_env[@]}" \
            "$editor" --user-data-dir "$state" --shared-data-dir "$state/shared" --extensions-dir ${extensionDir} --disable-extension tombi-toml.tombi "$@"
          ;;
        mesa)
          mkdir -p "$cache"
          wrapper="$(nix build --out-link "$cache/mesa" --print-out-paths \
            github:nix-community/nixGL/4306ae1d15adf3d386f1462b330d4f2648404711#nixVulkanIntel)"
          exec "$wrapper/bin/nixVulkanIntel" "$editor" --user-data-dir "$state" --shared-data-dir "$state/shared" --extensions-dir ${extensionDir} --disable-extension tombi-toml.tombi "$@"
          ;;
        none)
          exec "$editor" --user-data-dir "$state" --shared-data-dir "$state/shared" --extensions-dir ${extensionDir} --disable-extension tombi-toml.tombi "$@"
          ;;
        *) echo "RSCODE_GPU_WRAPPER must be auto, nvidia, mesa, or none." >&2; exit 2 ;;
      esac
    '';
  };
  check = pkgs.runCommand "rscode-v-check" { nativeBuildInputs = [ pkgs.jq pkgs.diffutils pkgs.python3 ]; } ''
    test -x ${rscode}/bin/rscode
    test -x ${pkgs.vlang}/bin/v
    test -x ${vls}/bin/vls
    test -x ${launcher}/bin/rscode-v
    jq -e 'length == ${toString extensionCount} and ([.[].identifier.id | ascii_downcase] | unique | length == ${toString extensionCount})' ${extensionDir}/extensions.json
    ${lib.concatMapStringsSep "\n" (extension: ''
      test -f "${extensionDir}/${extension.vscodeExtUniqueId}/package.json"
    '') extensions}
    test -f ${extensionDir}/local-tools.rscode-shortcuts/extension.js
    jq -e '[.[].identifier.id] | index("local-tools.rscode-shortcuts") != null' ${extensionDir}/extensions.json
    jq -e '[.[].identifier.id] | index("vlanguage.vscode-vlang") != null' ${extensionDir}/extensions.json
    jq -e '[.[].identifier.id] | index("vadimcn.vscode-lldb") != null' ${extensionDir}/extensions.json
    jq -e '[.[].identifier.id] | index("usernamehw.errorlens") != null' ${extensionDir}/extensions.json
    jq -e '."v.vls.enable" == true and ."v.vls.inlayHints.enabled" == true and ."[v]"."editor.defaultFormatter" == "vlanguage.vscode-vlang" and ."[v]"."editor.insertSpaces" == false' ${settings}
    mkdir -p "$TMPDIR/home"
    export HOME="$TMPDIR/home"
    ${pkgs.vlang}/bin/v version
    # Verify VLS accepts an LSP initialize frame and returns capabilities.
    HOME="$TMPDIR/vls-home" XDG_CACHE_HOME="$TMPDIR/vls-cache" python3 - <<'PY'
import json, subprocess

message = {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"capabilities": {}}}
body = json.dumps(message).encode("utf-8")
frame = f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body
proc = subprocess.run(["${vls}/bin/vls"], input=frame, capture_output=True, timeout=10)
assert proc.returncode == 0, proc.stderr.decode(errors="replace")
response = proc.stdout.decode("utf-8")
assert '"capabilities"' in response and '"id":1' in response, response
PY
    # Exercise RSCode's real CLI extension scanner without starting a GUI.
    ELECTRON_RUN_AS_NODE=1 ${rscode}/lib/rscode/rscode /app/out/cli.js \
      --user-data-dir "$TMPDIR/user" --extensions-dir ${extensionDir} \
      --list-extensions > "$TMPDIR/actual"
    jq -r '.[].identifier.id | ascii_downcase' ${extensionDir}/extensions.json | sort > "$TMPDIR/expected"
    sort "$TMPDIR/actual" > "$TMPDIR/sorted"
    diff -u "$TMPDIR/expected" "$TMPDIR/sorted"
    python3 -m unittest discover -s ${./.} -p "test_trust_project.py"
    touch "$out"
  '';
in {
  inherit launcher check extensionDir settings;
}
