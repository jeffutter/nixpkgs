{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    cargo
    cargo-clean-all
    cargo-outdated
    clippy
    rust-analyzer
    rustc
    rustfmt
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
    # rustaceanvim's adapter gets tests from rust-analyzer, so it sees macro-generated
    # ones. neotest-rust only finds literal #[test] functions in the source.
    plugins.neotest.settings.adapters = [
      { __raw = "require('rustaceanvim.neotest')"; }
    ];

    plugins.treesitter.grammarPackages = with pkgs.vimPlugins.nvim-treesitter.builtGrammars; [
      rust
      toml
    ];
  };
}
