{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    cargo
    cargo-bloat
    cargo-criterion
    cargo-cross
    cargo-expand
    cargo-flamegraph
    cargo-generate
    cargo-llvm-lines
    cargo-outdated
    cargo-watch
    cargo-workspaces
    cargo-udeps
    clippy
    rust-analyzer
    rustc
    rustfmt
    sqlx-cli
  ];

  programs.nixvim = {
    # Managed by rustaceanvim
    lsp.servers.rust_analyzer.enable = false;

    lsp.keymaps = [
      {
        mode = "n";
        key = "<leader>Rr";
        action = "<cmd>RustLsp runnables<CR>";
        options.desc = "Rust Runnables";
      }
      {
        mode = "n";
        key = "<leader>dR";
        action = "<cmd>RustLsp debuggables<CR>";
        options.desc = "Rust Debuggables";
      }
      {
        mode = "n";
        key = "<leader>Ra";
        action = "<cmd>RustLsp codeAction<CR>";
        options.desc = "Code Action (Rust)";
      }
      {
        mode = "n";
        key = "<leader>Rh";
        action = "<cmd>RustLsp hover actions<CR>";
        options.desc = "Hover Actions (Rust)";
      }
      {
        mode = "n";
        key = "<leader>Rm";
        action = "<cmd>RustLsp expandMacro<CR>";
        options.desc = "Expand Macro";
      }
      {
        mode = "n";
        key = "<leader>RM";
        action = "<cmd>RustLsp rebuildProcMacros<CR>";
        options.desc = "Rebuild Proc Macros";
      }
      {
        mode = "n";
        key = "<leader>Rd";
        action = "<cmd>RustLsp openDocs<CR>";
        options.desc = "Open Docs";
      }
      {
        mode = "n";
        key = "<leader>Rc";
        action = "<cmd>RustLsp openCargo<CR>";
        options.desc = "Open Cargo.toml";
      }
      {
        mode = "n";
        key = "<leader>Rg";
        action = "<cmd>RustLsp crateGraph<CR>";
        options.desc = "Crate Graph";
      }
    ];

    plugins.rustaceanvim.enable = true;
    plugins.neotest.adapters.rust = {
      enable = true;
      # adapter.root caches cargo metadata under the crate dir but returns workspace_root;
      # filter_dir then misses the cache and runs a blocking Job in a fast event (E5560).
      package = pkgs.vimPlugins.neotest-rust.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./rust/neotest-rust-cache.patch ];
      });
    };

    plugins.treesitter.grammarPackages = with pkgs.vimPlugins.nvim-treesitter.builtGrammars; [
      rust
      toml
    ];
  };
}
