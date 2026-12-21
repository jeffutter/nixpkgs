{ pkgs, inputs, ... }:

# A herdr-automations gate; its automation entry lives only in the machine's automations.yaml.
let
  herdr-app = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.herdr-app;
in
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "review-spawner";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.gnused
        pkgs.jq
        pkgs.gh
        pkgs.git
        herdr-app
      ];
      text = builtins.readFile ./review-spawner.sh;
    })
  ];
}
