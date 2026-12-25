{ config, ... }:
let
  # store へコピーせず dotfiles を直接指し、編集を switch なしで反映する
  instructions = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/.config/claude/CLAUDE.md";
in
{
  # 個人用の指示を Claude Code 以外のエージェントと共有する。
  # Claude Code だけに向けた指示は .config/claude/rules/ に置く。
  home.file.".freehand/AGENTS.md".source = instructions;
  home.file.".codex/AGENTS.md".source = instructions;
  home.file.".gemini/AGENTS.md".source = instructions;
}
