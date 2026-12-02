# Mango Nothing Shell

A **Nothing OS + macOS inspired** desktop shell built 100% natively in **Quickshell (QML)** for **MangoWC**.

> **Maintenance & Contributions:** This project is open-source under the MIT License. I am no longer actively adding new features myself—**all pull requests, forks, and community improvements are welcome!** I will test and merge incoming PRs.

## One-Click Install (Arch / Linux)
```bash
git clone https://github.com && cd mango-nothing-shell && ./install.sh
```

## NixOS (Home Manager Flake)
```nix
{
  imports = [ inputs.mango-nothing-shell.homeManagerModules.default ];
  programs.mangoNothingShell.enable = true;
}
```

## Keybindings
| Shortcut | Action |
| :--- | :--- |
| `Super + Space` | App Launcher |
| `Super + A` | Control Center |
| `Super + S` | Interactive Screenshot Menu |
| `Super + Shift + S` | Quick Area Screenshot (Copy + Save) |
| `Super + W` | Wallpaper Switcher |
| `Super + .` | Emoji Picker |
| `Super + Shift + V` | Clipboard History (Auto-Paste) |
| `Super + Escape` | Power Menu |

## Credits
- **Created by:** [saixc](https://github.com)
- **Co-developed with:** Gemini (Google AI)

## License
Distributed under the **MIT License**. See `LICENSE` for details.
