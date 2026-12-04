{
  config,
  lib,
  pkgs,
  myvars,
  ...
}: let
  cfg = config.myconfig.core.git;
in {
  config = lib.mkMerge [
    # Git configuration
    (lib.mkIf cfg.enable {
      # `programs.git` will generate the config file: ~/.config/git/config
      # to make git use this config file, `~/.gitconfig` should not exist!
      #
      #    https://git-scm.com/docs/git-config#Documentation/git-config.txt---global
      home.activation.removeExistingGitconfig = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
        rm -f ${config.home.homeDirectory}/.gitconfig
      '';

      home.packages = with pkgs; [
        act # Run GitHub Actions locally
      ];

      programs.git = {
        enable = true;
        lfs.enable = true;

        ignores = [
          ".DS_Store"
          ".vscode"
          ".jj"
          ".claude"
          ".direnv"
          ".envrc"
          ".inbox"
          "CLAUDE.local.md"
        ];

        includes = [
          # {
          #   # use diffrent email & name for work
          #   path = "~/work/.gitconfig";
          #   condition = "gitdir:~/work/";
          # }
        ];

        settings = {
          user.name = myvars.userfullname;
          user.email = myvars.useremail;

          init.defaultBranch = "main";
          push.autoSetupRemote = true;
          pull.rebase = true;
          merge.conflictStyle = "zdiff3";
          rebase.autostash = true;
          rebase.autosquash = true;

          url = {
            "git@github.com:" = {insteadOf = "https://github.com/";};
          };

          alias = {
            # common aliases
            br = "branch";
            co = "checkout";
            st = "status";
            ls = "log --pretty=format:\"%C(yellow)%h%Cred%d\\\\ %Creset%s%Cblue\\\\ [%cn]\" --decorate";
            ll = "log --pretty=format:\"%C(yellow)%h%Cred%d\\\\ %Creset%s%Cblue\\\\ [%cn]\" --decorate --numstat";
            cm = "commit -m"; # commit via `git cm <message>`
            ca = "commit -am"; # commit all changes via `git ca <message>`
            dc = "diff --cached";
            pf = "push --force-with-lease";
            pum = "pull upstream main";

            amend = "commit --amend -m"; # amend commit message via `git amend <message>`
            unstage = "reset HEAD --"; # unstage file via `git unstage <file>`
            merged = "branch --merged"; # list merged(into HEAD) branches via `git merged`
            unmerged = "branch --no-merged"; # list unmerged(into HEAD) branches via `git unmerged`
            nonexist = "remote prune origin --dry-run"; # list non-exist(remote) branches
          };
        };
      };

      # A syntax-highlighting pager in Rust(2019 ~ Now)
      programs.delta = {
        enable = true;
        enableGitIntegration = true;
        options = {
          diff-so-fancy = true;
          line-numbers = true;
          true-color = "always";
          light = false;
          # features => named groups of settings, used to keep related settings organized
          # features = "";
        };
      };
    })

    # Jujutsu configuration
    (lib.mkIf cfg.jujutsu.enable {
      home.packages = with pkgs; [
        lazyjj # A simple TUI for jujutsu
        jjui # An alternative TUI for jujutsu
      ];

      # Central location for jj workspaces created via the `wa` alias,
      # keyed by repository name underneath.
      home.sessionVariables.JJ_WORKSPACES = "${config.xdg.dataHome}/jj-workspaces";

      programs.jujutsu = {
        enable = true;

        settings = {
          user.name = myvars.userfullname;
          user.email = myvars.useremail;

          git = {
            auto-local-bookmark = true;

            fetch = ["origin" "upstream"];
            push = "origin";

            # Don't include changes with the description containing "private:*"
            # in the commit history
            private-commits = "description(glob:'private:*')";
          };

          ui = {
            default-command = "l";
            conflict-marker-style = "git";
          };

          revset-aliases = {
            "closest_bookmark(to)" = "heads(::to & bookmarks())";
            "closest_pushable(to)" = "heads(::to & mutable() & ~description(exact:\"\") & (~empty() | merges()))";
          };

          aliases = {
            ",," = ["edit" "@+"];
            ".." = ["edit" "@-"];
            a = ["abandon"];
            c = ["commit"];
            clone = ["git" "clone" "--colocate"];
            e = ["edit"];
            f = ["git" "fetch"];
            fetch = ["git" "fetch"];
            init = ["git" "init" "--colocate"];
            l = ["log"];
            la  = [ "log" "--revisions" "::" ];
            lp  = [ "log" "--patch" ];
            lpa = [ "log" "--patch" "--revisions" "::" ];
            ls  = [ "log" "--summary" ];
            lsa = [ "log" "--summary" "--revisions" "::" ];
            mine = [ "bookmark" "list" "--revisions" "mine()" ];
            r = ["rebase"];
            res = ["resolve"];
            p = ["git" "push"];
            push = ["git" "push"];
            s = ["squash"];
            si = ["squash" "interactive"];
            tug = ["bookmark" "move" "--from" "closest_bookmark(@)" "--to" "closest_pushable(@)"];
            u = ["undo"];
            w = ["show" "closest_bookmark(@)"];

            # Workspace commands
            wa = [
              "util"
              "exec"
              "--"
              "bash"
              "-c"
              ''
                set -euo pipefail
                [ "$#" -ge 1 ] || {
                  printf 'usage: jj wa NAME [workspace-add options...]\n' >&2
                  exit 2
                }
                name=$1
                shift
                case "$name" in
                  ""|default|[!A-Za-z0-9]*|*[!A-Za-z0-9._-]*)
                    printf 'invalid workspace name: %s\n' "$name" >&2
                    exit 2
                    ;;
                esac
                base="''${JJ_WORKSPACES:-''${XDG_DATA_HOME:-$HOME/.local/share}/jj-workspaces}"
                case "$base" in
                  /*) ;;
                  *)
                    printf 'workspace base must be an absolute path: %s\n' "$base" >&2
                    exit 2
                    ;;
                esac
                root=$(jj workspace root --name default)
                dest="$base/$(basename "$root")/$name"
                mkdir -p "$(dirname "$dest")"
                jj workspace add --name "$name" "$@" "$dest"
              ''
              "jj-wa"
            ];
            wo = ["util" "exec" "--" "bash" "-c" "name=$(jj workspace list | fzf | cut -d':' -f1); [ -z \"$name\" ] && exit 0; jj workspace root --name \"$name\"" "jj-wo"];
            wff = [
              "util"
              "exec"
              "--"
              "bash"
              "-c"
              ''
                f() {
                  root=$(jj workspace root --name "$1") &&
                    jj workspace forget "$1" &&
                    rm -rf "$root" &&
                    echo "Deleted workspace: $1"
                }
                if [ "$#" -gt 0 ]; then
                  for n in "$@"; do f "$n"; done
                else
                  jj workspace list |
                    fzf --multi |
                    cut -d':' -f1 |
                    while IFS= read -r n; do
                      [ -n "$n" ] && f "$n"
                    done
                fi
              ''
              "jj-wff"
            ];
          };
        };
      };
    })
  ];
}
