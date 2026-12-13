{ lib, ... }:

{
  # Keys trusted for SSH-signed commits. The work host replaces this with its own key.
  home.file.".ssh/allowed_signers".text = lib.mkDefault ''
    jeff@jeffutter.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFdcZzshajKcShGRcADGbH2V3Dzjv+C65imbg2/B6gkh
  '';

  programs.difftastic = {
    enable = true;
    git = {
      enable = true;
    };
  };

  programs.git = {
    enable = true;
    settings = {
      aliases = {
        dft = "difftool";
        diffp = "--no-ext-diff";
      };
      user = {
        name = "Jeffery Utter";
        email = "jeff@jeffutter.com";
      };
      gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
      github = {
        user = "jeffutter";
      };
      fetch = {
        prune = true;
      };
      pull = {
        rebase = false;
      };
      init = {
        defaultBranch = "main";
      };
    };
    ignores = [
      ".DS_Store?"
      ".Spotlight-V100"
      ".Trashes"
      "._*"
      ".aider*"
      ".direnv"
      ".elixir_ls"
      ".envrc"
      ".expert"
      ".pi/continue/"
      ".vscode"
      ".zvec-grep/"
      "DS_Store"
      "Thumbs.db"
      "ehthumbs.db"
      "hs_err*"
      "project-notes.org"
      "project_notes.org"
      "shell.nix"
    ];
  };
}
