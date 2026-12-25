{
  inputs,
  lib,
  config,
  pkgs,
  ...
}:
let
  mergeJson = import ../lib/merge-json.nix { inherit lib pkgs; };
  configDir = "${config.home.homeDirectory}/.gemini/config";
  guard-and-guide = inputs.guard-and-guide.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # agy のツール名と引数を Claude Code の形に、拒否の応答を agy の形に変換する。
  # agy は hook の異常終了を「許可」とみなすため、変換に失敗したときも明示的に拒否を返す。
  guardHook = pkgs.writeShellScript "antigravity-guard-and-guide" ''
    set -euo pipefail
    jq=${lib.getExe pkgs.jq}
    trap 'echo "{\"decision\":\"deny\",\"reason\":\"guard-and-guide hook failed\"}"; exit 0' ERR
    result=$("$jq" -ce '
      def need: . // error("missing argument");
      .toolCall as {$name, $args}
      | ($args | .Path // .AbsolutePath // .TargetFile) as $path
      | {hook_event_name: "PreToolUse"} + (
          if $name == "run_command" then
            {tool_name: "Bash", tool_input: {command: ($args.CommandLine | need)}}
          else
            {
              tool_name: (if $name | test("^(read|view)_") then "Read" elif $name | test("^write_") then "Write" else "Edit" end),
              tool_input: {file_path: ($path | need)}
            }
          end
        )
    ' | ${lib.getExe guard-and-guide})
    if [[ -z "$result" ]]; then
      echo '{}'
    else
      "$jq" -c '{decision: "deny", reason: (.hookSpecificOutput.permissionDecisionReason // tostring)}' <<< "$result"
    fi
  '';
in
{
  home.packages = [
    inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli
  ];

  # agy は信頼済みディレクトリの絶対パスを同じ settings.json に書き込む
  home.activation.antigravitySettings =
    mergeJson "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json"
      {
        # コマンドを確認なしで実行する。書き込み先は cage、危険なコマンドは下の hook で制限する
        toolPermission = "always-proceed";
      };

  home.activation.antigravityHooks = mergeJson "${configDir}/hooks.json" {
    guard-and-guide.PreToolUse = [
      {
        # 文書にあるのは *_file の3つ。残りはバイナリに含まれる別名で、どちらが来ても検査する
        matcher = "^(run_command|read_file|view_file|write_file|write_to_file|edit_file|replace_file_content)$";
        hooks = [
          {
            type = "command";
            command = "${guardHook}";
            timeout = 10;
          }
        ];
      }
    ];
  };

  home.activation.antigravityMcp = mergeJson "${configDir}/mcp_config.json" {
    mcpServers.fff = {
      command = "fff-mcp";
      args = [ "--no-update-check" ];
    };
  };
}
