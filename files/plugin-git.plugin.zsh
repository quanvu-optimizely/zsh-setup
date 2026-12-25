# plugin-git for zsh
# A port of https://github.com/jhillyerd/plugin-git (fish) to zsh.
# Fish "abbreviations" become zsh aliases; fish functions become zsh functions.
#
# Differences from the fish version:
#   - visible expansion needs the zsh-abbr plugin (otherwise plain aliases are used)
#   - `gclean!!` is named `gnuke` because zsh treats `!!` as "previous command"

# ---------------------------------------------------------------- helpers

__git.current_branch() {
  { git symbolic-ref HEAD || git rev-parse --short HEAD || return; } 2>/dev/null | sed -e 's|^refs/heads/||'
}

# Use init.defaultBranch if it is set and exists, otherwise main if it exists, else master.
__git.default_branch() {
  command git rev-parse --git-dir &>/dev/null || return
  local default_branch
  default_branch=$(command git config --get init.defaultBranch)
  if [[ -n $default_branch ]] && command git show-ref -q --verify "refs/heads/$default_branch"; then
    echo $default_branch
  elif command git show-ref -q --verify refs/heads/main; then
    echo main
  else
    echo master
  fi
}

# Use develop if it exists, otherwise dev.
__git.develop_branch() {
  command git rev-parse --git-dir &>/dev/null || return
  if command git show-ref -q --verify refs/heads/develop; then
    echo develop
  else
    echo dev
  fi
}

__git.branch_has_wip() {
  git log -n 1 2>/dev/null | grep -q -- "--wip--"
}

# Delete multiple branches. Pass --force (or -f) first to use -D instead of -d.
__git.delete_branches() {
  local delete_flag=-d branch
  if [[ $1 == -f || $1 == --force ]]; then
    delete_flag=-D
    shift
  fi
  for branch in "$@"; do
    [[ -n $branch ]] && git branch $delete_flag "$branch"
  done
}

# -------------------------------------------------------------- functions

# Work in progress: save and restore a WIP commit.
gwip() {
  git add -A
  git rm ${(f)"$(git ls-files --deleted)"} 2>/dev/null
  git commit -m "--wip--" --no-verify
}

gunwip() {
  git log -n 1 | grep -q -- "--wip--" && git reset HEAD~1
}

# Rename branch 'old' to 'new', including in the origin remote.
grename() {
  if (( $# != 2 )); then
    echo "Usage: grename old_branch new_branch"
    return 1
  fi
  git branch -m "$1" "$2" &&
    git push origin ":$1" &&
    git push --set-upstream origin "$2"
}

# Delete all branches merged in current HEAD, including squashed ones.
# Add --gone (or -g) to also delete branches whose remote branch is gone.
gbda() {
  local default_branch current branch merge_base
  default_branch=$(__git.default_branch)
  current=$(__git.current_branch)

  if [[ $1 == -g || $1 == --gone ]]; then
    __git.delete_branches --force ${(f)"$(
      git for-each-ref refs/heads/ --format='%(refname:short) %(upstream:track)' |
        command awk '$2 == "[gone]" { print $1 }'
    )"}
  fi

  # *: current branch, +: current branch on worktree.
  __git.delete_branches ${(f)"$(
    git branch --merged |
      command grep -vE '^\*|^\+|^\s*(master|main|develop)\s*$' |
      sed -e 's/^[[:space:]]*//'
  )"}

  # Squash-merged branches.
  for branch in ${(f)"$(git for-each-ref refs/heads/ --format='%(refname:short)')"}; do
    [[ $branch == $default_branch || $branch == $current ]] && continue
    merge_base=$(git merge-base $default_branch $branch)
    if [[ $(git cherry $default_branch $(git commit-tree "$(git rev-parse "${branch}^{tree}")" -p $merge_base -m _)) == -* ]]; then
      __git.delete_branches --force $branch
    fi
  done
}

# List local branches and display their age.
gbage() {
  git for-each-ref --sort=committerdate refs/heads/ \
    --format="%(HEAD) %(color:yellow)%(refname:short)%(color:reset) - %(color:red)%(objectname:short)%(color:reset) - %(contents:subject) - %(authorname) (%(color:green)%(committerdate:relative)%(color:reset))"
}

# Pipe `git diff` to `view`.
gdv() { git diff -w "$@" | view -; }

# List temporarily ignored files.
gignored() { git ls-files -v | grep "^[[:lower:]]" "$@"; }

# git log at requested pretty level.
glp() { [[ -n $1 ]] && git log --pretty=$1; }

# Print path relative to repository root.
grel() {
  local repoDir
  repoDir=$(git rev-parse --show-prefix)
  [[ -n $repoDir ]] && echo "/$repoDir" || echo "/"
}

# cd into the top of the current repository or submodule.
grt() { cd "$(git rev-parse --show-toplevel || echo .)"; }

# Test a command against staged changes only, e.g. `gtest make test`.
gtest() {
  local cmdstatus
  git stash push -q --keep-index --include-untracked || return
  command "$@"
  cmdstatus=$?
  # reset + restore prevents merge conflicts when popping the stash.
  git reset -q
  git restore .
  git stash pop -q --index || return $?
  return $cmdstatus
}

# List tags matching prefix.
gtl() { git tag --sort=-v:refname -n -l "$1"\*; }

# -------------------------------------------------------------- shortcuts
# With zsh-abbr loaded (list it BEFORE plugin-git in plugins=(...)), shortcuts
# are abbreviations: they expand visibly when you press space or enter, like
# fish. Without it they fall back to plain aliases.
# Set PLUGIN_GIT_NO_ABBR=1 to always use aliases.

if (( $+functions[abbr] || $+commands[abbr] )) && [[ -z $PLUGIN_GIT_NO_ABBR ]]; then
  __git.sc() { abbr --session --quiet -- "$1=$2"; }
else
  __git.sc() { alias -- "$1=$2"; }
fi

# git abbreviations
__git.sc 'g' 'git'
__git.sc 'ga' 'git add'
__git.sc 'gaa' 'git add --all'
__git.sc 'gau' 'git add --update'
__git.sc 'gapa' 'git add --patch'
__git.sc 'gap' 'git apply'
__git.sc 'gb' 'git branch -vv'
__git.sc 'gba' 'git branch -a -v'
__git.sc 'gban' 'git branch -a -v --no-merged'
__git.sc 'gbd' 'git branch -d'
__git.sc 'gbD' 'git branch -D'
__git.sc 'ggsup' 'git branch --set-upstream-to=origin/$(__git.current_branch)'
__git.sc 'gbl' 'git blame -b -w'
__git.sc 'gbs' 'git bisect'
__git.sc 'gbsb' 'git bisect bad'
__git.sc 'gbsg' 'git bisect good'
__git.sc 'gbsr' 'git bisect reset'
__git.sc 'gbss' 'git bisect start'
__git.sc 'gc' 'git commit -v'
__git.sc 'gc!' 'git commit -v --amend'
__git.sc 'gcn!' 'git commit --no-edit --amend'
__git.sc 'gca' 'git commit -v -a'
__git.sc 'gca!' 'git commit -v -a --amend'
__git.sc 'gcan!' 'git commit -a --no-edit --amend'
__git.sc 'gcv' 'git commit -v --no-verify'
__git.sc 'gcav' 'git commit -a -v --no-verify'
__git.sc 'gcav!' 'git commit -a -v --no-verify --amend'
__git.sc 'gcm' 'git commit -m'
__git.sc 'gcam' 'git commit -a -m'
__git.sc 'gcs' 'git commit -S'
__git.sc 'gcs!' 'git commit -S --amend'
__git.sc 'gscam' 'git commit -S -a -m'
__git.sc 'gcfx' 'git commit --fixup'
__git.sc 'gcf' 'git config --list'
__git.sc 'gcl' 'git clone'
__git.sc 'gclean' 'git clean -di'
__git.sc 'gclean!' 'git clean -dfx'
__git.sc 'gnuke' 'git reset --hard && git clean -dfx'
__git.sc 'gcount' 'git shortlog -sn'
__git.sc 'gcp' 'git cherry-pick'
__git.sc 'gcpa' 'git cherry-pick --abort'
__git.sc 'gcpc' 'git cherry-pick --continue'
__git.sc 'gd' 'git diff'
__git.sc 'gdca' 'git diff --cached'
__git.sc 'gds' 'git diff --stat'
__git.sc 'gdsc' 'git diff --stat --cached'
__git.sc 'gdt' 'git diff-tree --no-commit-id --name-only -r'
__git.sc 'gdw' 'git diff --word-diff'
__git.sc 'gdwc' 'git diff --word-diff --cached'
__git.sc 'gdto' 'git difftool'
__git.sc 'gdg' 'git diff --no-ext-diff'
__git.sc 'gignore' 'git update-index --assume-unchanged'
__git.sc 'gf' 'git fetch'
__git.sc 'gfa' 'git fetch --all --prune'
__git.sc 'gfm' 'git fetch origin $(__git.default_branch) --prune && git merge FETCH_HEAD'
__git.sc 'gfo' 'git fetch origin'
__git.sc 'gl' 'git pull'
__git.sc 'ggl' 'git pull origin $(__git.current_branch)'
__git.sc 'gll' 'git pull origin'
__git.sc 'glr' 'git pull --rebase'
__git.sc 'glg' 'git log --stat'
__git.sc 'glgg' 'git log --graph'
__git.sc 'glgga' 'git log --graph --decorate --all'
__git.sc 'glo' 'git log --oneline --decorate --color'
__git.sc 'glog' 'git log --oneline --decorate --color --graph'
__git.sc 'gloga' 'git log --oneline --decorate --color --graph --all'
__git.sc 'glom' 'git log --oneline --decorate --color $(__git.default_branch)..'
__git.sc 'glod' 'git log --oneline --decorate --color develop..'
__git.sc 'gloo' 'git log --pretty=format:'\''%C(yellow)%h %Cred%ad %Cblue%an%Cgreen%d %Creset%s'\'' --date=short'
__git.sc 'gm' 'git merge'
__git.sc 'gma' 'git merge --abort'
__git.sc 'gmt' 'git mergetool --no-prompt'
__git.sc 'gmom' 'git merge origin/$(__git.default_branch)'
__git.sc 'gp' 'git push'
__git.sc 'gp!' 'git push --force-with-lease'
__git.sc 'gpo' 'git push origin'
__git.sc 'gpo!' 'git push --force-with-lease origin'
__git.sc 'gpv' 'git push --no-verify'
__git.sc 'gpv!' 'git push --no-verify --force-with-lease'
__git.sc 'ggp' 'git push origin $(__git.current_branch)'
__git.sc 'ggp!' 'git push origin $(__git.current_branch) --force-with-lease'
__git.sc 'gpu' 'git push origin $(__git.current_branch) --set-upstream'
__git.sc 'gpoat' 'git push origin --all && git push origin --tags'
__git.sc 'ggpnp' 'git pull origin $(__git.current_branch) && git push origin $(__git.current_branch)'
__git.sc 'gr' 'git remote -vv'
__git.sc 'gra' 'git remote add'
__git.sc 'grb' 'git rebase'
__git.sc 'grba' 'git rebase --abort'
__git.sc 'grbc' 'git rebase --continue'
__git.sc 'grbi' 'git rebase --interactive'
__git.sc 'grbm' 'git rebase $(__git.default_branch)'
__git.sc 'grbmi' 'git rebase $(__git.default_branch) --interactive'
__git.sc 'grbmia' 'git rebase $(__git.default_branch) --interactive --autosquash'
__git.sc 'grbom' 'git fetch origin $(__git.default_branch) && git rebase FETCH_HEAD'
__git.sc 'grbomi' 'git fetch origin $(__git.default_branch) && git rebase FETCH_HEAD --interactive'
__git.sc 'grbomia' 'git fetch origin $(__git.default_branch) && git rebase FETCH_HEAD --interactive --autosquash'
__git.sc 'grbd' 'git rebase develop'
__git.sc 'grbdi' 'git rebase develop --interactive'
__git.sc 'grbdia' 'git rebase develop --interactive --autosquash'
__git.sc 'grbs' 'git rebase --skip'
__git.sc 'ggu' 'git pull --rebase origin $(__git.current_branch)'
__git.sc 'grev' 'git revert'
__git.sc 'grh' 'git reset'
__git.sc 'grhh' 'git reset --hard'
__git.sc 'grhpa' 'git reset --patch'
__git.sc 'grm' 'git rm'
__git.sc 'grmc' 'git rm --cached'
__git.sc 'grmv' 'git remote rename'
__git.sc 'grpo' 'git remote prune origin'
__git.sc 'grrm' 'git remote remove'
__git.sc 'grs' 'git restore'
__git.sc 'grset' 'git remote set-url'
__git.sc 'grss' 'git restore --source'
__git.sc 'grst' 'git restore --staged'
__git.sc 'grup' 'git remote update'
__git.sc 'grv' 'git remote -v'
__git.sc 'gsh' 'git show'
__git.sc 'gsd' 'git svn dcommit'
__git.sc 'gsr' 'git svn rebase'
__git.sc 'gsb' 'git status -sb'
__git.sc 'gss' 'git status -s'
__git.sc 'gst' 'git status'
__git.sc 'gsta' 'git stash'
__git.sc 'gstd' 'git stash drop'
__git.sc 'gstl' 'git stash list'
__git.sc 'gstp' 'git stash pop'
__git.sc 'gsts' 'git stash show --text'
__git.sc 'gsu' 'git submodule update'
__git.sc 'gsur' 'git submodule update --recursive'
__git.sc 'gsuri' 'git submodule update --recursive --init'
__git.sc 'gts' 'git tag -s'
__git.sc 'gtv' 'git tag | sort -V'
__git.sc 'gsw' 'git switch'
__git.sc 'gswc' 'git switch --create'
__git.sc 'gunignore' 'git update-index --no-assume-unchanged'
__git.sc 'gup' 'git pull --rebase'
__git.sc 'gpr' 'git pull --rebase'
__git.sc 'gupv' 'git pull --rebase -v'
__git.sc 'gprv' 'git pull --rebase -v'
__git.sc 'gupa' 'git pull --rebase --autostash'
__git.sc 'gpra' 'git pull --rebase --autostash'
__git.sc 'gupav' 'git pull --rebase --autostash -v'
__git.sc 'gprav' 'git pull --rebase --autostash -v'
__git.sc 'gprom' 'git pull --rebase origin $(__git.default_branch)'
__git.sc 'gpromi' 'git pull --rebase=interactive origin $(__git.default_branch)'
__git.sc 'gprum' 'git pull --rebase upstream $(__git.default_branch)'
__git.sc 'gprumi' 'git pull --rebase=interactive upstream $(__git.default_branch)'
__git.sc 'gwch' 'git log -p --abbrev-commit --pretty=medium --raw --no-merges'

# git checkout abbreviations
__git.sc 'gco' 'git checkout'
__git.sc 'gcb' 'git checkout -b'
__git.sc 'gcod' 'git checkout $(__git.develop_branch)'
__git.sc 'gcom' 'git checkout $(__git.default_branch)'

# git flow abbreviations
__git.sc 'gfb' 'git flow bugfix'
__git.sc 'gff' 'git flow feature'
__git.sc 'gfr' 'git flow release'
__git.sc 'gfh' 'git flow hotfix'
__git.sc 'gfs' 'git flow support'
__git.sc 'gfbs' 'git flow bugfix start'
__git.sc 'gffs' 'git flow feature start'
__git.sc 'gfrs' 'git flow release start'
__git.sc 'gfhs' 'git flow hotfix start'
__git.sc 'gfss' 'git flow support start'
__git.sc 'gfbt' 'git flow bugfix track'
__git.sc 'gfft' 'git flow feature track'
__git.sc 'gfrt' 'git flow release track'
__git.sc 'gfht' 'git flow hotfix track'
__git.sc 'gfst' 'git flow support track'
__git.sc 'gfp' 'git flow publish'

# git worktree abbreviations
__git.sc 'gwt' 'git worktree'
__git.sc 'gwta' 'git worktree add'
__git.sc 'gwtls' 'git worktree list'
__git.sc 'gwtlo' 'git worktree lock'
__git.sc 'gwtmv' 'git worktree move'
__git.sc 'gwtpr' 'git worktree prune'
__git.sc 'gwtrm' 'git worktree remove'
__git.sc 'gwtulo' 'git worktree unlock'

# GitLab push options
__git.sc 'gmr' 'git push origin $(__git.current_branch) --set-upstream -o merge_request.create'
__git.sc 'gmwps' 'git push origin $(__git.current_branch) --set-upstream -o merge_request.create -o merge_request.merge_when_pipeline_succeeds'

unfunction __git.sc
