{
  inputs,
  lib,
  config,
  pkgs,
  ...
}:
let
  mergeJson = import ../lib/merge-json.nix { inherit lib pkgs; };
  guard-and-guide = inputs.guard-and-guide.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # freehand の hook は入力の形も拒否の伝え方も Claude Code と違うため、両方を変換する。
  # guard-and-guide は拒否を exit 0 + JSON で返すが、freehand は非 0 終了だけを拒否とみなす。
  # LIMITATION: freehand のツールは bash だけなので、rules.toml の File / Read / Write / Edit 向けルールは効かない。
  guardHook = pkgs.writeShellScript "freehand-guard-and-guide" ''
    set -euo pipefail
    jq=${lib.getExe pkgs.jq}
    result=$("$jq" -c '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd, tool_input: {command}}' \
      | ${lib.getExe guard-and-guide})
    [[ -z "$result" ]] && exit 0
    "$jq" -r '.hookSpecificOutput.permissionDecisionReason // .' <<< "$result" >&2
    exit 1
  '';
in
{
  # freehand は信頼済みディレクトリの絶対パスを同じ config.json に書き込む
  home.activation.freehandSettings = mergeJson "${config.home.homeDirectory}/.freehand/config.json" {
    model = "gpt-6.3-astra";
    # 名前に KEY / SECRET / TOKEN を含む環境変数を、モデルが実行するコマンドに渡さない
    shell_environment_policy.ignore_default_excludes = false;
    hooks.pre_bash = [ "${guardHook}" ];
    # persistent にしない: 常駐プロセスは作業ディレクトリで区別されず、別リポジトリの索引を返しうる
    mcp_servers.fff = {
      command = "fff-mcp";
      args = [ "--no-update-check" ];
    };
  };
}
