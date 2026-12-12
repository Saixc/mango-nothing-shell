{
  description = "100% Native Nothing OS + macOS inspired Quickshell setup for MangoWM";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }: {
    homeManagerModules.default = { config, lib, pkgs, ... }:
      let
        cfg = config.programs.mangoNothingShell;
      in {
        options.programs.mangoNothingShell = {
          enable = lib.mkEnableOption "100% Native Nothing OS + macOS inspired Quickshell for MangoWM";
          manageMangoConfig = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to manage ~/.config/mango/config.conf via Home Manager.";
          };
          enableSystemdService = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Auto-start and supervise Quickshell via systemd user session.";
          };
        };

        config = lib.mkIf cfg.enable {
          home.packages = with pkgs; [
            mango
            quickshell
            nerd-fonts.jetbrains-mono
          ];

          xdg.configFile."quickshell" = {
            source = ./config/quickshell;
            recursive = true;
          };

          xdg.configFile."mango/config.conf" = lib.mkIf cfg.manageMangoConfig {
            source = ./config/mango/config.conf;
          };

          systemd.user.services.quickshell = lib.mkIf cfg.enableSystemdService {
            Unit = {
              Description = "Mango Nothing Shell (Quickshell)";
              PartOf = [ "graphical-session.target" ];
              After = [ "graphical-session.target" ];
            };
            Service = {
              ExecStart = "${pkgs.quickshell}/bin/qs";
              Restart = "on-failure";
              RestartSec = 2;
            };
            Install = {
              WantedBy = [ "graphical-session.target" ];
            };
          };
        };
      };
  };
}
