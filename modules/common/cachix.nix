{
  ...
}:
{
  nix.settings = {
    substituters = [
      "https://cache.nixos.org"
      "https://jeffutter.cachix.org"
      "https://nix-community.cachix.org"
      "https://colmena.cachix.org"
      "https://cache.numtide.com"
      # Homelab Attic cache: private and LAN only. Needs a pull token in
      # /etc/nix/netrc: `machine attic.home.jeffutter.com password <token>`
      "https://attic.home.jeffutter.com/homelab"
    ];

    trusted-public-keys = [
      "jeffutter.cachix.org-1:ANzVqMBfIdjVJm1I7wAD/Dmr7hkqtsX6gWf+VXvC7Uw="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "colmena.cachix.org-1:7BzpDnjjH8ki2CT3f6GdOk7QAzPOl+1t3LvTLXqYcSg="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "homelab:vqSrdRSWeZIerT95vvZ5DpIHq7yya/CkbC43ka211yo="
    ];

    # Away from the LAN the Attic cache cannot be reached. Build instead of failing.
    connect-timeout = 5;
    fallback = true;
  };

}
