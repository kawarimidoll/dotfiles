---
paths:
  - .github/workflows/*.yml
  - .github/workflows/*.yaml
---

GitHub Actions workflowファイルを編集した場合、必ず以下のコマンドで検証を行うこと:

```bash
nix shell nixpkgs#jactionlint nixpkgs#shellcheck -c jactionlint --profile correctness
, zizmor -p .github/workflows/*
, ghalint run
```

- `,` は nix-comma によるコマンド呼び出し
- jactionlint は shellcheck が PATH に無いと `run:` のシェル検査を省いて成功扱いにするため、
  `nix shell` で一緒に用意する
- 検証コマンドが警告・エラーなしで通ることを確認してから完了とする
