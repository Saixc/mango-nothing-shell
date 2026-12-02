{
  description = "Nothing OS + macOS inspired Quickshell setup for MangoWC";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }: {
    homeManagerModules.default = { config, lib, pkgs, ... }:
      let cfg = config.programs.mangoNothingShell; in {
        options.programs.mangoNothingShell = {
          enable = lib.mkEnableOption "Nothing OS + macOS inspired Quickshell for MangoWC";
          manageMangoConfig = lib.mkOption { type = lib.types.bool; default = true; };
        };
        config = lib.mkIf cfg.enable {
          home.packages = with pkgs; [
            quickshell wl-clipboard cliphist wtype brightnessctl
            playerctl networkmanager bluez nerd-fonts.jetbrains-mono
          ];
          xdg.configFile."quickshell" = { source = ./config/quickshell; recursive = true; };
          xdg.configFile."mango/config.conf" = lib.mkIf cfg.manageMangoConfig { source = ./config/mango/config.conf; };
        };
      };
  };
}
