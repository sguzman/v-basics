# v-basics

Self-contained Nix flake, V language playground, and reusable **RSCode V IDE profile**.

`v-basics` pins `github:NixOS/nixpkgs/nixos-26.11` as its sole flake input and ships everything needed to edit, format, vet, test, debug, and run V projects without depending on `nix-pilot`.

## Quickstart

Enter the CLI development shell:

```bash
nix develop
```

This opens the packaged Fish shell. From there, run an example with:

```bash
v version
v test examples/ring_buffer
v run examples/ring_buffer
v run examples/hello_world
```

Fish loads your usual home configuration. The dev shell provides Starship, McFly, `mcfly-fzf`, fzf, zoxide, `fd`, and eza (plus an `exa` compatibility command for the config-store alias). McFly uses the fuzzy mode and Vim key scheme from config-store. `nix-output-monitor` is available as `nom` for your Fish `nix` wrapper.

Run a single command without opening Fish with `nix develop --command v version`.

Launch RSCode with the isolated V profile on this repo:

```bash
nix run .#rscode-v -- .
```

Each runnable example lives in its own directory under `examples/`. In RSCode, `Ctrl+Shift+B` runs the example containing the active `.v` file; the Test, Check, Vet, Format, and F5 debug tasks follow that same directory. The editor's **Run Code** action does too.

(`nix run .#rscode -- .` is provided as an alias.)

Use the profile on **any** V project directory:

```bash
nix run .#rscode-v -- /path/to/your-v-project
# or from another repo:
nix run github:sguzman/v-basics#rscode-v -- .
```

Build a GC root for the launcher:

```bash
nix build .#rscode-v
```

## Profile layout and isolation

- **State directory:** `${XDG_STATE_HOME:-$HOME/.local/state}/rscode/v` (separate from `~/.local/state/rscode/python`)
- **Settings:** Immutable Nix store file symlinked to `User/settings.json`. Existing user-managed files or non-Nix symlinks are never overwritten.
- **Integrated terminal:** Uses the profile's packaged Bash, so terminals and shell tasks do not depend on the host's default shell being available.
- **Extensions:** Immutable Nix store directory passed via `--extensions-dir`. Add or update extensions in `profiles/rscode/v.nix` and rebuild.
- **NVIDIA / Vulkan cache:** Shared across RSCode profiles at `${XDG_STATE_HOME:-$HOME/.local/state}/rscode/graphics/nvidia`. The launcher checks for and reuses any already-rooted `nixVulkanNvidia-<version>` wrapper before inspecting the Nix store or downloading anything, so switching between Python and V profiles never re-downloads NVIDIA utilities.
  - Set `RSCODE_GPU_WRAPPER=auto|nvidia|mesa|none` to override wrapper selection (default: `auto`).
  - Startup logs append to `~/.local/state/rscode/v/launcher.log`.
- **Folder trust:** Launching with a single local directory registers it in the V profile's isolated SQLite trust database (`shared/sharedStorage/state.vscdb`). Root and home directories are never auto-trusted. Set `RSCODE_TRUST_PROJECT=0` to skip.

## Included extensions

General extensions carried over from the RSCode Python profile:

- `local-tools.rscode-shortcuts` (bundled Hyprland shortcuts: `Ctrl+Alt+Shift+F6..F11`)
- `kamadorueda.alejandra` (Nix formatter)
- `formulahendry.code-runner` (configured with `v run` for V files)
- `bbenoist.nix` (Nix syntax)
- `jnoortheen.nix-ide` (Nix LSP via `nixd`)
- `vscode-icons-team.vscode-icons` (icon theme)
- `tamasfe.even-better-toml` (TOML LSP/formatting via Nix `taplo`; bundled `tombi-toml.tombi` is disabled)
- `eamodio.gitlens` (Git history and blame)
- `usernamehw.errorlens` (inline diagnostics across V, Nix, and TOML)

V language extensions:

- `vlanguage.vscode-vlang` (`0.2.1` from nixpkgs — syntax, VLS integration, CodeLens, tasks, test explorer, built-in coverage highlighting)
- `vadimcn.vscode-lldb` (`1.12.2` from nixpkgs — CodeLLDB native debugger; press `F5` with the included launch config to compile with `v -g` and debug)

> **Why `vscode-vlang` + `vls` instead of `v-analyzer`?**
> Upstream `vlang/v-analyzer` is archived. `vlang/vscode-vlang` and `vlang/vls` are actively maintained; `packages/vls.nix` builds the latest `vls` commit compatible with nixpkgs `vlang 0.5.2` (`0.0.2-unstable-2026-07-26`, before `vls` moved to post-0.5.2 `json2`/`v.pref` APIs), patches its stdio reader so initialize requests are answered while the editor pipe remains open, and wraps it with `VLS_V_COMMAND` pointing to the wrapped `v` compiler.

> **Inline diagnostics:**
> `vscode-vlang 0.2.1` relies on VLS diagnostics without its own built-in Error Lens, so `usernamehw.errorlens` renders inline diagnostics cleanly across V, Nix, and TOML.

## Stabilized V settings

- `v.executablePath` → Nix-wrapped `v` (`0.5.2`)
- `v.vls.enable` → `true`
- `v.vls.command` → Nix-built `vls` (`0.0.2-unstable-2026-07-26`)
- `v.vls.diagnostics` → `true`
- `v.vls.inlayHints.enabled` → `true`
- `editor.inlayHints.enabled` → `on`
- `v.vls.coverage.enabled` → `true`
- `code-runner.executorMap.v` → Nix-wrapped `v run`
- `[v]` → format on save with `vlanguage.vscode-vlang`, hard tabs (`insertSpaces: false`, `tabSize: 4`)

## Verification

```bash
nix flake check --no-build
nix build .#checks.x86_64-linux.rscode-v -L
nix develop . --command bash -euo pipefail -c '
  v version
  v fmt -verify examples/ring_buffer
  v vet -W examples/ring_buffer
  v -check examples/ring_buffer
  v test examples/ring_buffer
  v run examples/ring_buffer
  v run examples/hello_world
'
```
