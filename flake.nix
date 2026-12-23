{
  description = "Nexus Flutter Flake";

  inputs = {
    self.submodules = true;
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nix2flatpak = {
      url = "github:Henry-Hiles/nix2flatpak/quad/feat/system-bus";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    boring_webrtc = {
      url = "git+https://git.federated.nexus/boring-webrtc/boring_webrtc";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.testbeds.follows = "testbeds";
    };
    testbeds = {
      url = "git+https://git.federated.nexus/Henry-Hiles/testbeds";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # For the end-to-end tests, with the built-in LiveKit token service from
    # https://forgejo.ellis.link/continuwuation/continuwuity/pulls/2671
    continuwuity = {
      url = "git+https://forgejo.ellis.link/Henry-Hiles/continuwuity?ref=quad/fednex";
      inputs.flake-parts.follows = "flake-parts";
    };
  };

  outputs =
    {
      flake-parts,
      nixpkgs,
      self,
      ...
    }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ ./linux/nix ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
    };
}
