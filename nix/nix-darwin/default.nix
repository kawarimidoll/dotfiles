{
  inputs,
  pkgs,
  lib,
  ...
}:
let
  # sleepwatcher 代替の常駐バイナリ (github:kawarimidoll/neoki)
  neoki = inputs.neoki.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  # デフォルトの ca-bundle.crt は TRUSTED CERTIFICATE 形式(trust/reject属性付き)を
  # 含むため、OpenSSL 3.x が一部のルートCAを reject しcurlのSSL検証が失敗する。
  # no-trust-rules版(標準PEM形式のみ)に切り替え、Mozilla バンドルにないルートCAを
  # macOS システム証明書で補完する。
  # ref: NixOS の security.pki.useCompatibleBundle 相当 (nix-darwin には未実装)
  security.pki.certificateFiles = lib.mkForce [
    "${pkgs.cacert}/etc/ssl/certs/ca-no-trust-rules-bundle.crt"
    "/etc/ssl/cert.pem" # macOS system CA store
  ];

  # sudo を Touch ID (と Apple Watch) で認証する。/etc/pam.d/sudo_local に
  # pam_tid.so を書き出す。OS アップデートで消えない側のファイルなので再設定不要。
  security.pam.services.sudo_local.touchIdAuth = true;

  # unstable nixpkgs の nixos-render-docs が --toc-depth を廃止(→ --sidebar-depth)
  # したが、現行 nix-darwin(最新 HEAD)が未追随で option manual のビルドが失敗する。
  # 上流 nix-darwin が対応したら両方削除して戻す。
  #   - documentation.enable: 自 system の darwin-help/manual を無効化
  #   - darwin-uninstaller: 内部で別 darwin-system を評価し(docs 既定 on)同じ manual を
  #     引き込むため無効化(why-depends で確認)
  documentation.enable = false;
  system.tools.darwin-uninstaller.enable = false;

  nix = {
    gc = {
      automatic = true;
      interval = {
        Hour = 9;
        Minute = 0;
      };
      options = "--delete-older-than 7d";
    };
    optimise.automatic = true;
    settings = {
      experimental-features = "nix-command flakes";
      max-jobs = 8;
      download-buffer-size = 134217728; # 128MiB
      trusted-users = [
        "root"
        "kawarimidoll"
      ];
      extra-substituters = [
        "https://kawarimidoll.cachix.org"
        # llm-agents (agent-browser 等) のビルド済みバイナリ取得元。flake の nixConfig
        # で宣言されているが非対話ビルドでは無視されるため明示追加する。無いと pnpm 11 の
        # ローカルビルドにフォールバックし darwin で SIGKILL (exit 137) する
        "https://cache.numtide.com"
        # arto のレンダラ資産(pnpm, 固定出力)取得元。arto 本体は nixpkgs ズレで当たらないが
        # renderer-assets は content-addressed なので arto.cachix.org から取得できる。
        "https://arto.cachix.org"
        # neovim-nightly-overlay のビルド済みバイナリ取得元(aarch64-darwin も対象)。
        # 無いとキャッシュ済み nightly も取得できずローカルビルドになる。ただし最新 nightly は
        # CI の push より先行するとヒットしない(flake update 直後は数時間〜1日ラグあり)。
        "https://nix-community.cachix.org"
        # felis のビルド済みバイナリ取得元。flake の nixConfig は input 側には反映されない。
        "https://nix-cache.natsukium.com"
      ];
      extra-trusted-public-keys = [
        "kawarimidoll.cachix.org-1:43W5G98mVTyDaMeG7ZGzx4h/be5u4ULUGV/9svLjKJY="
        "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        "arto.cachix.org-1:yaH0JQomRJTosIcTh2xZPKBEny41D7h6QUePYQzWYqc="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "niks3-1:SoIFTPtiPoCW3/OzUkIBKlLG5znMZfbihlr11XAOles="
      ];
    };
    linux-builder = {
      enable = true;
      package =
        inputs.nixpkgs-stable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.darwin.linux-builder;
    };
  };

  # services.nix-daemon.enable = true;

  # Disable /etc/zshrc and /etc/zshenv generation
  programs.zsh.enable = false;

  # fonts = {
  #   packages = with pkgs; [
  #     hackgen-nf-font
  #     moralerspace-hwnf
  #     moralerspace-nf
  #     nerd-fonts.departure-mono
  #     nerd-fonts.symbols-only
  #     noto-fonts-color-emoji
  #     scientifica
  #     twitter-color-emoji
  #     udev-gothic-nf
  #   ];
  # };

  # to enable/disable borders temporary, run:
  # launchctl stop/start org.nixos.jankyborders
  # the value itself lives in ../magiwa.nix, which magiwa's gap math depends on
  services.jankyborders = {
    enable = true;
    style = "square"; # NSConvolutionOverride で直角にしたウィンドウ角に合わせる
    width = (import ../magiwa.nix).borderWidth;
    hidpi = true;
    active_color = "0xc0ff00f2";
    inactive_color = "0xff0080ff";
  };

  system = {
    primaryUser = "kawarimidoll";
    stateVersion = 5;

    # デフォルトキーボードショートカットの無効化 (symbolic hotkeys)
    # CustomUserPreferences."com.apple.symbolichotkeys" は AppleSymbolicHotKeys
    # 辞書全体を置換して既存エントリを消すため、-dict-add で対象 ID のみ上書きする
    activationScripts.postActivation.text =
      let
        disabledHotkeys = [
          28 # スクリーンショット: 画面をファイルに保存 (Cmd+Shift+3)
          29 # スクリーンショット: 画面をクリップボードにコピー
          30 # スクリーンショット: 選択範囲をファイルに保存 (Cmd+Shift+4)
          31 # スクリーンショット: 選択範囲をクリップボードにコピー
          60 # 入力ソース: 前の入力ソースを選択 (Ctrl+Space)
          61 # 入力ソース: 次のソースを選択 (Ctrl+Opt+Space)
          64 # Spotlight: 検索 (Cmd+Space)
          65 # Spotlight: Finder検索ウィンドウ (Cmd+Opt+Space)
          233 # ウィンドウ: しまう
          # 234-236 は未確認のため除外(おそらく「一般」カテゴリの残り)
          237 # ウィンドウ: 画面いっぱい
          238 # ウィンドウ: 中央
          239 # ウィンドウ: 元のサイズに戻す
          240 # ウィンドウ: 左半分にタイル
          241 # ウィンドウ: 右半分にタイル
          242 # ウィンドウ: 上半分にタイル
          243 # ウィンドウ: 下半分にタイル
          244 # ウィンドウ: 左上クォーター
          245 # ウィンドウ: 右上クォーター
          246 # ウィンドウ: 左下クォーター
          247 # ウィンドウ: 右下クォーター
          248 # ウィンドウ: 左右に整理
          249 # ウィンドウ: 右左に整理
          250 # ウィンドウ: 上下に整理
          251 # ウィンドウ: 下上に整理
        ];
        asUser = "launchctl asuser \"$(id -u -- kawarimidoll)\" sudo --user=kawarimidoll --";
        disableCmds = lib.concatMapStringsSep "\n" (
          id:
          "${asUser} defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add ${toString id} '<dict><key>enabled</key><false/></dict>'"
        ) disabledHotkeys;
      in
      ''
        ${disableCmds}
        # タップでクリック。com.apple.mouse.tapBehavior は ByHost(currentHost)設定で、
        # nix-darwin の system.defaults は -currentHost を使わない(一般ドメインにしか
        # 書けない)ため、UI トグルが読む currentHost 値をここで書く。
        # trackpad.Clicking だけではこの値が 0 のままで有効にならない。
        ${asUser} defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
        # デフォルトアプリ。nix-darwin に宣言的なオプションが無いため duti で LaunchServices に書く
        ${asUser} ${lib.getExe pkgs.duti} -s com.lambdalisue.Arto net.daringfireball.markdown all
        # 再ログインせずに設定を反映する
        ${asUser} /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
        # メニューバー項目 (CustomUserPreferences の controlcenter 設定) を反映する
        ${asUser} killall ControlCenter || true
        # Spotlight は使わない。
        # 検索のプライバシー除外は保護領域の plist にしかなく宣言的に書けないため、
        # 選択的な除外ではなく全ボリュームのインデックスを止める
        mdutil -i off -d -a > /dev/null || true
        # 既存インデックスの削除。インデックス停止後は消す対象が無いだけなので毎回走っても問題ない
        mdutil -E -a > /dev/null || true
      '';
    defaults = {
      NSGlobalDomain = {
        AppleShowAllExtensions = true;
        KeyRepeat = 1; # リピート速度: 最速
        InitialKeyRepeat = 12; # リピート開始までの時間: 最速
        "com.apple.trackpad.scaling" = 1.0; # 軌跡の速さ (0-3)
      };
      # 書き込みには darwin-rebuild を実行するターミナルにフルディスクアクセスが必要
      universalaccess.mouseDriverCursorSize = 2.0;
      menuExtraClock.IsAnalog = true;
      trackpad = {
        Clicking = true; # タップでクリック
        FirstClickThreshold = 0; # クリックの強さ: 軽い (0/1/2)
        SecondClickThreshold = 0; # 強めのクリックの強さ: 軽い (0/1/2)
      };
      finder = {
        AppleShowAllFiles = true;
        AppleShowAllExtensions = true;
        # デフォルトの表示形式 ("Nlsv"=リスト, "icnv"=アイコン, "clmv"=カラム, "Flwv"=ギャラリー)
        FXPreferredViewStyle = "Nlsv";
      };
      dock = {
        autohide = true;
        show-recents = false;
        orientation = "bottom";
        show-process-indicators = false; # 起動済みアプリのインジケータを非表示
        # Dock にアプリを常駐させない (起動中のアプリとゴミ箱のみ表示)
        persistent-apps = [ ];
      };
      # 純正のドラッグタイリングは magiwa のエッジスナップと二重に発火するため切る。
      # Option アクセラレータ (画面端に届かなくてもタイル候補を出す) も同様。
      WindowManager = {
        EnableTilingByEdgeDrag = false;
        EnableTopTilingByEdgeDrag = false;
        EnableTilingOptionAccelerator = false;
      };
      # メニューバー項目の表示設定 (18 = 表示, 24 = 非表示)
      # Battery / WiFi は system.defaults.controlcenter に未実装のため、
      # controlcenter モジュールと同じ ByHost ドメインへ直接書き込む
      CustomUserPreferences = {
        "~kawarimidoll/Library/Preferences/ByHost/com.apple.controlcenter" = {
          Battery = 24;
          WiFi = 24;
        };
        # ネットワーク共有 (SMB/AFP) 上に .DS_Store を書き込まない
        "com.apple.desktopservices".DSDontWriteNetworkStores = true;
        # ウィンドウ角丸の半径 (macOS 26.4+, 1 = 標準ウィンドウ / 2 = パネル)。
        # 直角は OmniWM に倣い 0 でなく 0.01。反映にはアプリの再起動が必要
        NSGlobalDomain = {
          NSConvolutionOverride1 = 0.01;
          NSConvolutionOverride2 = 0.01;
        };
      };
    };
  };

  # sleepwatcher 代替 (neoki)。~/.sleep ~/.wakeup ~/.lock ~/.unlock 等を対応イベントで実行。
  # lock/unlock は loginwindow が配信する通知のため、GUI セッションで動く user agent にする。
  launchd.user.agents.neoki = {
    command = lib.getExe neoki;
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
    };
  };
}
