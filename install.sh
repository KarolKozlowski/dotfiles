#!/bin/bash
#
# Script for managing config files from git repository
# by Karol Kozlowski
# https://github.com/KarolKozlowski

use_force=false
if [[ "${1:-}" == "--force" ]]; then
  use_force=true
  shift
fi

if [[ $# -gt 0 ]]; then
  echo "Usage: $0 [--force]" >&2
  exit 2
fi

# List of managed config files
CONFIGS=()
CONFIGS+=(.stignore .stignore.global)
CONFIGS+=(.inputrc .inputrc-sol) # inputrc
CONFIGS+=(.screenrc) # screen
CONFIGS+=(.tmux .tmux.conf) # tmux
CONFIGS+=(.vimrc .vim) # vim
CONFIGS+=(.shellrc) # generic shell
CONFIGS+=(.bashrc) # bash
CONFIGS+=(.autoenv) # other
CONFIGS+=(.oh-my-zsh .zshrc .zsh .p10k.zsh) # zsh
CONFIGS+=(.gnupg/gpg-agent.conf .gnupg/gpg.conf) # gpg
CONFIGS+=(.gitconfig .gitignore-global) # git

# List of managed config files, linked into ~/.config instead of ~
# (named after the XDG Base Directory spec, which defines ~/.config)
CONFIGS_XDG=()
CONFIGS_XDG+=(nvim)     # neovim
CONFIGS_XDG+=(opencode) # opencode

# List of stub files: copied from template on first install, then left
# untouched so host-specific edits are not overwritten (nor tracked back).
STUBS=()
STUBS+=(.stignore.local)
STUBS+=(.shellrc-local)

# List of config dirs that might be missing on target
# TODO: inherit this from config links
DIRS=()
DIRS+=(.gnupg)

# function for linking config files
link() {
  # takes 2 parameters:
  local source=$1
  local destination=$2
  local current_source
  local relative_source

  relative_source=$(realpath --relative-to="$(dirname "${destination}")" "${source}")

  if [[ -L ${destination} ]]; then
    if [ "$use_force" == "true" ]; then
      echo "${destination} link already exists, force update"
      rm "${destination}"
      ln -s "${relative_source}" "${destination}"
      echo "linked ${relative_source} to ${destination}"
    else
      current_source=$(readlink "${destination}")
      if [[ "${current_source}" == "${relative_source}" ]]; then
        echo "${destination} link is correct"
      else
        echo "${destination} link is incorrect"
        echo "  ${current_source} -> ${relative_source}"
      fi
    fi
  elif [[ -e ${destination} ]]; then
    echo "WARN: ${destination} already exists but is not a link (inspect manually)"
    # TODO: automation for removing here, but:
    # inspection diff/inspection would be too cumbersome
  else
    if [[ -e ${source} ]]; then
      ln -s "${relative_source}" "${destination}"
      echo "linked ${relative_source} to ${destination}"
    else
      echo "ERROR: ${source} does not exist"
    fi
  fi
}

# function for creating a stub file from a template, once
stub() {
  # takes 2 paremeters:
  source=$1
  destination=$2

  if [[ -e ${destination} ]]; then
    echo "${destination} already exists, leaving untouched"
  elif [[ -e ${source} ]]; then
    cp "${source}" "${destination}"
    echo "created ${destination} from ${source} template"
  else
    echo "ERROR: ${source} does not exist"
  fi
}

# save scripts directory
dotdir=$(dirname "$(readlink -f "$0")")

# ensure config dirs are present
for item in "${DIRS[@]}"; do
  mkdir -p "${HOME}/${item}"
done

# link files/dirs
for item in "${CONFIGS[@]}"; do
  link "${dotdir}/${item}" "${HOME}/${item}"
done

# link files/dirs targeting ~/.config
mkdir -p "${HOME}/.config"
for item in "${CONFIGS_XDG[@]}"; do
  link "${dotdir}/.config/${item}" "${HOME}/.config/${item}"
done

# create stub files from templates, if missing
for item in "${STUBS[@]}"; do
  stub "${dotdir}/${item}" "${HOME}/${item}"
done

# link custom oh-my-zsh plugins
for item in oh-my-zsh-plugins/*; do
    plugin_name=$(basename "${item}")
    link "${dotdir}/${item}" "${HOME}/.oh-my-zsh/custom/plugins/${plugin_name}"
done

