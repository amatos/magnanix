# Fonts


`den.aspects.fonts` (`modules/packages/fonts.nix`) installs fonts through Home Manager's `home.packages`. Every
font is currently installed from nixpkgs, and nixpkgs is the preferred source for fonts. Use a Homebrew cask
(`homebrew.casks` in the aspect's `darwin` class) only for a font with no Nix package. Casks should be the
exception, not the rule.

## Terminal font

The terminals and terminal-like views magnanix configures use Ioskeley Mono Term Nerd Font Mono
(`ioskeley-mono.term-nf`). Each app names the font in its own way:

| App          | Where                                                                               | Setting                                                     |
| ------------ | ----------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Ghostty      | `modules/packages/ghostty.nix`                                                      | `font-family = "IoskeleyMonoTerm Nerd Font Mono"`           |
| Zed terminal | `modules/users/<user>/configs/zed/settings.json` and `modules/packages/zed/zed.nix` | `terminal.font_family = "IoskeleyMonoTerm Nerd Font Mono"`  |
| Tower        | `modules/packages/tower.nix`                                                        | theme `font.name = "IoskeleyMonoTermNFM"` (PostScript name) |

Zed's tracked `settings.json` wins over the defaults in `zed.nix`, so change the font in both.

Each app falls back to its own default font on a host that doesn't include the `fonts` aspect. iTerm2 is installed
by hand and isn't managed here, so its font is set in iTerm2's own settings.
