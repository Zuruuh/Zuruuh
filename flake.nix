{
  description = "My NixOS system flake";
  outputs = { self, ... }:
    let
      inputs = (import ./.tack);
      root-overlay = final: prev:
        let system = prev.stdenv.hostPlatform.system; in {
          unstable = import inputs.nixpkgs-unstable {
            inherit system;
            config.allowUnfree = true;
          };
          previous = import inputs.nixpkgs-previous {
            inherit system;
          };
        };
      global-nodejs = (final: prev:
        let
          nodejs = final.nodejs_26;
        in
        {
          inherit nodejs;
          nodejs-slim = nodejs;
        });

      overlays = [
        root-overlay
        global-nodejs
      ];
    in
    {
      # sudo nixos-rebuild switch --flake ~/.dotfiles/#wsl
      nixosConfigurations.wsl = inputs.nixpkgs.lib.nixosSystem rec {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          outputs = self;
        };

        modules = [
          {
            nixpkgs.pkgs = import inputs.nixpkgs {
              inherit system overlays;
              config.allowUnfree = true;
            };
          }
          inputs.nixos-wsl.nixosModules.default
          ./nix/wsl.nix
          ./nix/packages.nix
        ];
      };

      darwinConfigurations =
        let
          system = "aarch64-darwin";
          pkgs = import inputs.nixpkgs {
            inherit system overlays;
            config.allowUnfree = true;
          };
        in
        {
          # nix run github:nix-darwin/nix-darwin#darwin-rebuild --extra-experimental-features 'nix-command flakes' -- switch --flake ~/.dotfiles
          # nix run nix-darwin/nix-darwin-25.05#darwin-rebuild -- switch --flake ~/.dotfiles
          # darwin-rebuild switch --flake ~/.dotfiles
          "STM-MBTech25" = inputs.nix-darwin.lib.darwinSystem {
            specialArgs = {
              inherit pkgs system inputs;
              inherit (pkgs) lib;
              outputs = self;
            };
            modules = [
              inputs.nix-homebrew.darwinModules.nix-homebrew
              inputs.mac-app-util.darwinModules.default
              ./nix/packages.nix
              ./nix/darwin.nix
            ];
          };
        };
    };
}
