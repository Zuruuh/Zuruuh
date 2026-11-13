{
  description = "My NixOS system flake";

  inputs = {
    # Packages
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    nixpkgs-previous.url = "github:nixos/nixpkgs/nixos-25.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";

    # Helpers
    flake-compat.url = "github:edolstra/flake-compat";
    flake-compat.flake = false;
    flake-utils.url = "github:numtide/flake-utils";

    # WSL
    nixos-wsl.url = "github:nix-community/NixOS-WSL";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";
    nixos-wsl.inputs.flake-compat.follows = "flake-compat";

    # MacOS
    nix-darwin.url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    mac-app-util.url = "github:hraban/mac-app-util";
    mac-app-util.inputs.nixpkgs.follows = "nixpkgs";
    mac-app-util.inputs.flake-utils.follows = "flake-utils";
    mac-app-util.inputs.flake-compat.follows = "flake-compat";
  };

  outputs = inputs@{ self, nixpkgs, nixos-wsl, nix-darwin, mac-app-util, ... }:
    let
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
      nixosConfigurations.wsl = nixpkgs.lib.nixosSystem rec {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          outputs = self;
        };

        modules = [
          {
            nixpkgs.pkgs = import nixpkgs {
              inherit system overlays;
              config.allowUnfree = true;
            };
          }
          nixos-wsl.nixosModules.default
          ./nix/wsl.nix
          ./nix/packages.nix
        ];
      };

      darwinConfigurations =
        let
          system = "aarch64-darwin";
          pkgs = import nixpkgs {
            inherit system overlays;
            config.allowUnfree = true;
          };
        in
        {
          # nix run github:nix-darwin/nix-darwin#darwin-rebuild --extra-experimental-features 'nix-command flakes' -- switch --flake ~/.dotfiles
          # nix run nix-darwin/nix-darwin-25.05#darwin-rebuild -- switch --flake ~/.dotfiles
          # darwin-rebuild switch --flake ~/.dotfiles
          "STM-MBTech25" = nix-darwin.lib.darwinSystem {
            specialArgs = {
              inherit pkgs system inputs;
              inherit (pkgs) lib;
              outputs = self;
            };
            modules = [
              inputs.nix-homebrew.darwinModules.nix-homebrew
              mac-app-util.darwinModules.default
              ./nix/packages.nix
              ./nix/darwin.nix
            ];
          };
        };
    };
}
