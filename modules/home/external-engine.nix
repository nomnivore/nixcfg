{
  config,
  pkgs,
  lib,
  vars,
  ...
}:

/*
  External repo engine.

  Declare GitHub repos under `modules.extRepos.<name>`:
    repo  = "owner/name";                       # cloned to <flake>/external/<name>
    links = { ".config/foo" = "subdir"; };      # home path -> path inside the repo
                                                # ("." links the repo root)

  Links are out-of-store symlinks, so edits in the repo apply immediately.
  On every home-manager activation (and whenever `nx-ext-sync` is run), missing
  repos are cloned and existing ones are updated with `git pull --ff-only --autostash`. Failures only print
  a warning to the home-manager service journal (journalctl -u home-manager-<user>).
*/
let
  externalDir = "${config.home.homeDirectory}/${vars.flakePath}/external";
  cfg = config.modules.extRepos;

  # Build `home.file` symlink entries for one repo.
  generateLinks =
    repoName: repoCfg:
    lib.mapAttrs' (
      homePath: repoPath:
      let
        targetPath =
          if repoPath == "." || repoPath == "" then
            "${externalDir}/${repoName}"
          else
            "${externalDir}/${repoName}/${repoPath}";
      in
      {
        name = homePath;
        value = {
          source = config.lib.file.mkOutOfStoreSymlink targetPath;
        };
      }
    ) repoCfg.links;

  # Build the shell snippet that clones or updates one repo.
  # --autostash keeps local uncommitted edits from blocking the fast-forward.
  generateSyncScript = repoName: repoCfg: ''
    REPO_PATH="${externalDir}/${repoName}"

    if [ ! -d "$REPO_PATH/.git" ]; then
      echo "External repo '${repoName}' is missing or broken. Cloning..."
      rm -rf "$REPO_PATH"
      mkdir -p "$(dirname "$REPO_PATH")"

      # dynamically construct the url from shorthand
      if ${pkgs.git}/bin/git clone "https://github.com/${repoCfg.repo}.git" "$REPO_PATH"; then
        echo "Successfully cloned ${repoName}"
      else
        echo "ERROR: Failed to clone ${repoName}. Will automatically retry on next rebuild."
        mkdir -p "$REPO_PATH"
      fi
    else
      echo "Syncing upstream changes for '${repoName}'..."
      ${pkgs.git}/bin/git -C "$REPO_PATH" pull --ff-only --autostash || {
        echo "WARNING: Git pull failed for ${repoName}. Check for local conflicts."
      }
    fi
  '';

  # Standalone sync command. Home-manager only re-runs activation when the
  # generation changes, so `nx-update` calls this directly to pick up upstream
  # changes even when the config itself is unchanged.
  syncPackage = pkgs.writeShellScriptBin "nx-ext-sync" (
    lib.concatStringsSep "\n" (lib.mapAttrsToList generateSyncScript cfg)
  );
in
{
  options.modules.extRepos = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          repo = lib.mkOption { type = lib.types.str; };
          links = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
          };

        };
      }
    );
    default = { };
  };

  config = lib.mkIf (cfg != { }) {
    home.file = lib.mkMerge (lib.mapAttrsToList generateLinks cfg);

    home.packages = [ syncPackage ];

    home.activation.syncExternalRepos = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      $DRY_RUN_CMD ${lib.getExe syncPackage}
    '';
  };
}
