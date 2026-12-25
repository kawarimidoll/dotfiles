# アプリ自身も書き換える JSON 設定に、共有するキーだけをマージする activation を作る。
# home.file で配置しないのは、アプリの書き込みで symlink が壊れるか、書き込みが失敗するため。
# LIMITATION: nix 側から消したキーは実ファイルに残るので、手で消す。
{ lib, pkgs }:
target: value:
let
  settings = pkgs.writeText "shared-${baseNameOf target}" (builtins.toJSON value);
in
lib.hm.dag.entryAfter [ "writeBoundary" ] ''
  mergeLive=${lib.escapeShellArg target}
  mergeDir=$(dirname "$mergeLive")
  mergeResult=$(mktemp)
  if [[ ! -e "$mergeLive" ]]; then
    cat ${settings} > "$mergeResult"
  elif ! ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$mergeLive" ${settings} > "$mergeResult"; then
    warnEcho "$mergeLive をマージできないため変更しません"
    mergeResult=
  fi
  if [[ -n "$mergeResult" ]]; then
    [[ -d "$mergeDir" ]] || run install -d -m 700 "$mergeDir"
    run install -m 600 "$mergeResult" "$mergeLive"
  fi
''
