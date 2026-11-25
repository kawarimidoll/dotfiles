# https://github.com/fuzakebito/dotfiles/blob/v2/config/zsh/.zshrc
ZSHRC_DIR=${${(%):-%N}:A:h}

# https://zenn.dev/fuzmare/articles/zsh-source-zcompile-all
# source command override technique
function source {
  ensure_zcompiled $1
  builtin source $1
}
function ensure_zcompiled {
  local compiled="$1.zwc"
  if [[ ! -r "$compiled" || "$1" -nt "$compiled" ]]; then
    echo "Compiling $1"
    zcompile $1
  fi
}
# ensure_zcompiled ~/.zshrc

# eval_source: execute command, cache output, compile and source it
# Usage: eval_source some_command
# Cache file name is automatically generated from command name
# Example: eval_source starship init zsh → /tmp/zsh_starship.cache
# Example: eval_source /opt/homebrew/bin/brew shellenv → /tmp/zsh_brew.cache
function eval_source {
  local command="$1"
  # Extract command name: first word, basename if path
  local cache_name=$(basename "${command%% *}")
  local cache_file="/tmp/zsh_${cache_name}.cache"

  # Execute command and save output to cache file only if cache is missing or empty
  # 失敗・空出力をキャッシュすると、以後ずっと壊れた初期化が source され続けるため
  # 一時ファイルに書いて成功時だけ置き換える
  # 再起動直後は複数シェルが同時にここへ来るため、一時ファイルは PID で分けて mv で
  # 原子的に置き換える。zcompile の失敗は他シェルが先に .zwc を作った競合なので捨てる
  if [[ ! -s "$cache_file" ]]; then
    local tmp_file="$cache_file.$$"
    if ! eval "$@" >| "$tmp_file" || [[ ! -s "$tmp_file" ]]; then
      rm -f "$tmp_file"
      print -u2 "eval_source: '$*' failed or printed nothing; not cached"
      return 1
    fi
    mv -f "$tmp_file" "$cache_file"
    zcompile "$cache_file" 2>/dev/null
  fi

  # Source the cached file
  builtin source "$cache_file"
}

nix_daemon_cache='/tmp/zsh_nix-daemon.cache'
# 同時起動したシェルがコピー途中のファイルを source しないよう mv で置き換える
if [[ ! -f "$nix_daemon_cache" ]]; then
  cp '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' "$nix_daemon_cache.$$" &&
    mv -f "$nix_daemon_cache.$$" "$nix_daemon_cache"
fi
source "$nix_daemon_cache"
unset nix_daemon_cache

typeset -U path cdpath fpath manpath
for profile in ${(z)NIX_PROFILES}; do
 fpath+=($profile/share/zsh/site-functions $profile/share/zsh/$ZSH_VERSION/functions $profile/share/zsh/vendor-completions)
done

# sheldon cache technique
export SHELDON_CONFIG_DIR="$ZDOTDIR"
# export SHELDON_CONFIG_DIR="$ZSHRC_DIR/sheldon"
sheldon_cache="$SHELDON_CONFIG_DIR/sheldon.zsh"
sheldon_toml="$SHELDON_CONFIG_DIR/plugins.toml"
if [[ ! -r "$sheldon_cache" || "$sheldon_toml" -nt "$sheldon_cache" ]]; then
  sheldon source > $sheldon_cache
fi
source "$sheldon_cache"
unset sheldon_cache sheldon_toml

source $ZSHRC_DIR/eager.zsh
# DOT_DIR など settings.sh が使う環境変数は home-manager が定義する。
# nix store は書込不可で zcompile できないため builtin で読む。
builtin source ~/.nix-profile/etc/profile.d/hm-session-vars.sh
# 存在するかわからないファイルの読み込み
# source FILENAME 2>/dev/null || :
source "${DOT_DIR}/.config/sh/settings.sh" 2>/dev/null || :
source "${HOME}/.zshrc.local" 2>/dev/null || :
# typeset -U は配列 path への代入でしか効かず、上の PATH="...:$PATH" 形式の
# スカラー代入や親シェルから継承した重複は残るため、配列として再代入して除去する
path=($path)

zsh-defer zsh-defer unfunction source
