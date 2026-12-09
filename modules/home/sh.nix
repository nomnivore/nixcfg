{
  config,
  pkgs,
  vars,
  lib,
  ...
}:

{
  # terminal apps may come from packages.nix, cli-tools.nix, etc.
  # but anything referenced here should be defined here as well
  home.packages = with pkgs.unstable; [
    # cli utils
    lsd
    bat
    jq

  ];

  programs = {
    fzf.enable = true;

    atuin.enable = true;
    zoxide.enable = true;
    # zoxide.config = [ "--cmd cd" ]

    zsh = {
      enable = true;
      enableCompletion = true;

      dotDir = "${config.xdg.configHome}/zsh";

      antidote = {
        enable = true;
        useFriendlyNames = true;
        plugins = [
          "zsh-users/zsh-autosuggestions"
          "zsh-users/zsh-syntax-highlighting"
          "zsh-users/zsh-completions"
        ];
      };

      initContent = lib.mkOrder 550 ''
        zstyle ':completion:*' menu select
        fix-zsh-history() {
          local f="$HOME/.config/zsh/.zsh_history"
          unset HISTFILE
          cp "$f" "$f.bad" \
            && strings -eS "$f.bad" | awk '!/^:/ || /^: [0-9]+:[0-9]+;/' > "$f.new" \
            && mv "$f.new" "$f" \
            && echo "fixed: $(wc -l < "$f.bad") -> $(wc -l < "$f") lines (backup at $f.bad)" \
            && exec zsh
        }

      '';
    };

    oh-my-posh = {
      enable = true;
      package = pkgs.unstable.oh-my-posh;
      enableZshIntegration = true;
      # useTheme = "pure";
      settings = builtins.fromTOML (builtins.readFile ./zsh/omp-pure.toml);
    };
  };

  home.shellAliases = {
    rebuild = "sudo nixos-rebuild switch --flake ~/${vars.flakePath}";
    win = "powershell.exe";
    ls = "lsd";
    cat = "bat";
    nos = "nh os switch";
  };

  home.file.".config/zellij".source = ./zellij;

}
