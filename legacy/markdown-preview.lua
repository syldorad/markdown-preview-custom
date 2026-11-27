return {
  "iamcco/markdown-preview.nvim",
  event = "VeryLazy",
  ft = "markdown",
  -- ビルド: Windows ではプラグイン付属の install.cmd を使わない (理由は次のとおり)。
  --   * install.cmd は、cmd.exe のカレントフォルダ検索と PowerShell の
  --     Expand-Archive が正常に動くことを前提にしている。シェルを pwsh に
  --     している環境では名前が解決できず、直接実行しても Expand-Archive の
  --     側で失敗することがある。
  --   * しかも install.cmd は途中で失敗しても正常終了に見えるため、
  --     Lazy がビルド成功と誤認し、app/bin が無いまま気づけない。
  -- そのため Windows では、配布 zip を直接ダウンロードし、Windows 標準の
  -- tar で app/bin へ展開する。失敗した場合は error() で Lazy に伝える。
  -- Windows 以外では、従来どおり純正の mkdp#util#install() を使う。
  build = function(plugin)
    if vim.fn.has("win32") == 0 then
      vim.fn["mkdp#util#install"]()
      return
    end
    local app_dir = plugin.dir .. "/app"
    local package_json = plugin.dir .. "/package.json"
    local version = vim.fn.json_decode(table.concat(vim.fn.readfile(package_json), ""))["version"]
    local zip_name = "markdown-preview-win.zip"
    local zip_path = app_dir .. "/" .. zip_name
    local url = "https://github.com/iamcco/markdown-preview.nvim/releases/download/v" .. version .. "/" .. zip_name
    vim.fn.mkdir(app_dir .. "/bin", "p")
    vim.fn.system({ "curl.exe", "-fL", "-o", zip_path, url })
    if vim.v.shell_error ~= 0 then
      error("markdown-preview: 配布 zip のダウンロードに失敗しました (" .. url .. ")")
    end
    vim.fn.system({ "tar.exe", "-xf", zip_path, "-C", app_dir .. "/bin" })
    local extract_error = vim.v.shell_error
    vim.fn.delete(zip_path)
    if extract_error ~= 0 or vim.fn.filereadable(app_dir .. "/bin/markdown-preview-win.exe") == 0 then
      error("markdown-preview: zip の展開に失敗し、markdown-preview-win.exe が配置されませんでした")
    end
  end,
  init = function()
    -- プラグインの基本設定
    vim.g.mkdp_auto_start = 0
    vim.g.mkdp_auto_close = 1 -- プレビュー自動クローズを有効に
    vim.g.mkdp_echo_preview_url = true
    vim.g.mkdp_preview_options = {
      disable_sync_scroll = 0,
      hide_yaml_meta = 1,
    }

    -- == Mermaid 表示に関する注意点と対応 (2025/05/21 時点) ==
    --
    -- ## 問題点
    -- `iamcco/markdown-preview.nvim` プラグインは、デフォルトで内蔵している (または `build`
    -- スクリプト経由でダウンロードする) Mermaid.js のバージョンが古い (例: 10.2.3)。
    -- これにより、新しいMermaid構文 (特に複雑なスタイル指定など) を使用した際に、
    -- プレビューで "Syntax error in text mermaid version 10.2.3" のようなエラーが発生し、
    -- ダイアグラムが正しく表示されない。
    --
    -- ## 調査経緯と手動での暫定解決策
    -- 1. プラグインの `install.sh` ( `mkdp#util#install()` から呼び出される) は、
    --    Mermaidを含むバイナリまたはリソース群をダウンロードしている。
    -- 2. `app/package.json` にはMermaidの直接的な依存関係記述がなかったため、
    --    `build = "cd app && yarn install"` や `npm install` の方法ではMermaidバージョンは更新されなかった。
    --    (試行錯誤の結果、これらのコマンドは手動で配置した新しい `mermaid.min.js` を古いものに
    --     上書きしてしまう挙動が確認されたため、この方法は採用しない。)
    -- 3. プラグインのGitHubリポジトリのPull Request (例: #714) で、より新しいバージョンの
    --    `mermaid.min.js` (例: v11.4.1) への言及があった。
    -- 4. この新しいバージョンの `mermaid.min.js` をCDNなどからダウンロードし、
    --    プラグインのローカルディレクトリ内 (`app/_static/mermaid.min.js`) に手動で
    --    上書き保存することで、新しいMermaid構文が正しく表示されることを確認した。
    --
    -- ## このLuaスクリプトによる自動化アプローチ
    -- 上記の手動差し替えを行うと、Lazy.nvimが「ローカル変更あり」と検知し、
    -- プラグインのアップデート時に問題が生じる。
    -- そのため、このスクリプトでは以下の処理を行う:
    --   - ユーザーが指定した環境別の場所に「新しいMermaid.js (`mermaid.min.js.new`)」と
    --     「プラグイン純正の古いMermaid.js (`mermaid.min.js.org`)」をあらかじめ用意しておく。
    --   - Markdownプレビューを開始する際に、`mermaid.min.js.new` をプラグインの
    --     `app/_static/mermaid.min.js` にコピーする。
    --   - Markdownプレビューを終了する際 (またはNeovim終了時、バッファクローズ時) に、
    --     `mermaid.min.js.org` をプラグインの `app/_static/mermaid.min.js` にコピーして元に戻す。
    --   - 差し替え中は、保存フォルダにマーカーファイル (`mermaid.min.js.swapped`) を置く。
    --     Neovimが異常終了して戻し処理が走らなかった場合は、次回の起動時に
    --     マーカーが残っていることで検知し、純正へ自動で復元する。
    -- これにより、プレビュー時のみ新しいMermaidを利用しつつ、通常時はプラグインの
    -- ファイルをオリジナルの状態に保ち、Lazy.nvimの警告を回避することを目指す。
    -- > 参考 mermaid.min.js の簡単入手例 (ver 11系)
    -- > curl -OL {https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js}
    --
    -- ## 注意事項
    -- - この方法はプラグインの内部ファイル構造に依存するため、プラグインの
    --   アップデートでパスやファイル名が変更された場合、このスクリプトも修正が必要。
    -- - 下記 `user_mermaid_files_storage_dir` に、`.new` と `.org` の両方のJSファイルを
    --   正しく配置する必要がある。
    -- - 異常終了時の自動復元は次回起動時に行われる。それまでの間、プラグイン側の
    --   `mermaid.min.js` はユーザー版のままである点に留意すること。
    -- - プラグインが公式に新しいMermaidバージョンに対応した場合は、このスクリプトは不要になる。
    --   その際は、この `init` および `config` 内のMermaid関連のカスタム処理を削除すること。
    -- - プレビュー状態の判定には、プラグインがバッファローカル変数 `b:MarkdownPreviewToggleBool` を
    --   使用していることを前提とする (autoload/mkdp/util.vim の mkdp#util#toggle_preview() より)。
    --   ただし、markdown-previewは
    --   2022/5/13以降更新が滞っているのでおそらく本スタイルが最終形になるかと。

    -- == Mermaid.js 動的差し替え設定 ==

    -- ユーティリティ関数を読み込む (パスは実際の配置に合わせてください)
    local utils = require("default.core.functions") -- ** functions.luaへのパスに修正 **

    -- ユーザーが新しい/古い mermaid.min.js を保存しているディレクトリのパスを環境別に設定
    local user_mermaid_files_storage_dir
    local current_env = utils.get_environment()
    local path_sep = package.config:sub(1, 1) -- Luaのpackage.configからOSのパス区切り文字を取得 ('/' or '\')

    if current_env == "windows" then
      user_mermaid_files_storage_dir = vim.fn.expand("$USERPROFILE")
        .. path_sep
        .. ".local"
        .. path_sep
        .. "usr"
        .. path_sep
        .. "data"
        .. path_sep
        .. "nvim"
        .. path_sep
        .. "markdown-preview" -- ユーザー指定のパス (typo "preview" を維持)
    elseif current_env == "linux" or current_env == "wsl" or current_env == "unknown_unix" then
      user_mermaid_files_storage_dir = vim.fn.expand("~")
        .. path_sep
        .. ".local"
        .. path_sep
        .. "usr"
        .. path_sep
        .. "data"
        .. path_sep
        .. "nvim"
        .. path_sep
        .. "markdown-preview"
    else
      vim.notify(
        "Mermaid custom JS swapping is not configured for environment: "
          .. current_env
          .. ". Using Linux path as fallback.",
        vim.log.levels.WARN
      )
      user_mermaid_files_storage_dir = vim.fn.expand("~")
        .. path_sep
        .. ".local"
        .. path_sep
        .. "usr"
        .. path_sep
        .. "data"
        .. path_sep
        .. "nvim"
        .. path_sep
        .. "markdown-preview" -- フォールバック
    end

    -- ディレクトリパスの末尾にパス区切り文字を確実に追加
    if user_mermaid_files_storage_dir:sub(-1) ~= path_sep then
      user_mermaid_files_storage_dir = user_mermaid_files_storage_dir .. path_sep
    end

    local user_new_mermaid_path = user_mermaid_files_storage_dir .. "mermaid.min.js.new"
    local user_original_mermaid_path = user_mermaid_files_storage_dir .. "mermaid.min.js.org"
    -- 差し替え中であることを、プロセスをまたいで記録するマーカーファイル
    local swapped_marker_path = user_mermaid_files_storage_dir .. "mermaid.min.js.swapped"

    -- plugin_base_path や static_dir_path も同様に path_sep を使うことを検討できるが、
    -- vim.fn.stdpath() が返すパスの末尾や "/" の扱いは比較的安定していることが多いので、
    -- まずは user_mermaid_files_storage_dir 周辺を確実に修正する。
    local plugin_base_path_dir = vim.fn.stdpath("data")
    local plugin_base_path = plugin_base_path_dir .. path_sep .. "lazy" .. path_sep .. "markdown-preview.nvim"
    local static_dir_path = plugin_base_path .. path_sep .. "app" .. path_sep .. "_static"
    local live_mermaid_js_path = static_dir_path .. path_sep .. "mermaid.min.js"

    -- このグローバル変数は、現在ユーザー提供の新しいMermaid.jsが有効化されているかを示す
    _G._markdown_preview_mermaid_is_user_version = _G._markdown_preview_mermaid_is_user_version or false

    local function file_exists(path)
      if path == nil or vim.fn.empty(path) == 1 then
        return false
      end
      return vim.fn.filereadable(path) == 1
    end

    -- 指定されたバージョンの mermaid.min.js をプラグインの所定の場所にコピーする関数
    function _G.SwitchMermaidVersion(use_new_version)
      local source_js_path
      local version_type
      local copy_cmd_table

      if use_new_version then
        source_js_path = user_new_mermaid_path
        version_type = "new user-provided"
        if _G._markdown_preview_mermaid_is_user_version then
          vim.notify("User's mermaid.js is already active.", vim.log.levels.DEBUG)
          return true
        end
      else
        source_js_path = user_original_mermaid_path
        version_type = "original plugin"
        -- フラグが落ちていても、マーカーが残っていれば差し替え中とみなして復元を試みる
        if not _G._markdown_preview_mermaid_is_user_version and not file_exists(swapped_marker_path) then
          vim.notify("Original plugin's mermaid.js is already active or was not swapped.", vim.log.levels.DEBUG)
          return true
        end
      end

      if not file_exists(source_js_path) then
        vim.notify("Source mermaid.js (" .. version_type .. ") not found at: " .. source_js_path, vim.log.levels.ERROR)
        vim.notify(
          "Please ensure mermaid.min.js.new and mermaid.min.js.org are correctly placed in: "
            .. user_mermaid_files_storage_dir,
          vim.log.levels.ERROR
        )
        return false
      end

      -- リスト形式の system() はシェルを介さないため、パスをそのまま渡す。
      -- fnameescape() を付けると、空白を含むパスが壊れるので付けない。
      if utils.is_windows() then
        copy_cmd_table = {
          "cmd",
          "/C",
          "copy",
          "/Y",
          source_js_path,
          live_mermaid_js_path,
        }
      else
        copy_cmd_table = {
          "cp",
          "-f",
          source_js_path,
          live_mermaid_js_path,
        }
      end

      vim.notify("Executing copy: " .. table.concat(copy_cmd_table, " "), vim.log.levels.DEBUG)
      vim.fn.system(copy_cmd_table) -- シェルコマンドを実行

      if vim.v.shell_error ~= 0 then
        vim.notify(
          "Failed to copy " .. version_type .. " mermaid.min.js. Shell error: " .. vim.v.shell_error,
          vim.log.levels.ERROR
        )
        vim.notify("Command executed: " .. table.concat(copy_cmd_table, " "), vim.log.levels.ERROR)
        return false
      else
        if not file_exists(live_mermaid_js_path) then
          vim.notify(
            "Copied "
              .. version_type
              .. " mermaid.min.js, but target file "
              .. live_mermaid_js_path
              .. " not found after copy!",
            vim.log.levels.ERROR
          )
          return false
        end
      end

      vim.notify("Switched to " .. version_type .. " mermaid.min.js.", vim.log.levels.INFO)
      _G._markdown_preview_mermaid_is_user_version = use_new_version
      -- 差し替え状態をマーカーにも記録する (異常終了時の次回起動での復元に使う)
      if use_new_version then
        vim.fn.writefile({ os.date("%Y-%m-%d %H:%M:%S") }, swapped_marker_path)
      elseif file_exists(swapped_marker_path) then
        vim.fn.delete(swapped_marker_path)
      end
      return true
    end

    -- Neovim終了時にオリジナルに戻す
    vim.api.nvim_create_autocmd("VimLeavePre", {
      group = vim.api.nvim_create_augroup("RestoreOriginalMermaidOnExitMkdp", { clear = true }),
      pattern = "*",
      callback = function()
        if _G._markdown_preview_mermaid_is_user_version then
          vim.notify("Neovim exiting, restoring original plugin's mermaid.js...", vim.log.levels.INFO)
          _G.SwitchMermaidVersion(false) -- false を渡してオリジナルに戻す
        end
      end,
      desc = "Ensure original plugin's mermaid.js is restored before Neovim exits.",
    })

    -- Markdownバッファが閉じられる際にオリジナルに戻す (もしユーザー版JSがアクティブなら)
    vim.api.nvim_create_autocmd("BufUnload", {
      group = vim.api.nvim_create_augroup("RestoreOriginalMermaidOnBufCloseMkdp", { clear = true }),
      pattern = "*.md",
      callback = function(_)
        -- プレビューがアクティブだったかどうかの直接的な判断は難しい場合があるため、
        -- ここでは、もしユーザー版JSにスワップされたままなら、オリジナルに戻す、という動作にする。
        -- これにより、予期せずユーザー版のままになることを防ぐ。
        if _G._markdown_preview_mermaid_is_user_version then
          vim.notify(
            "Markdown buffer closed, checking mermaid.js status. Restoring original if needed...",
            vim.log.levels.INFO
          )
          _G.SwitchMermaidVersion(false)
        end
      end,
      desc = "Restore original plugin's mermaid.js when a Markdown buffer is closed if user version was active.",
    })

    -- 前回、差し替えたままNeovimが終了していたら、この起動で純正に戻す
    if file_exists(swapped_marker_path) then
      if vim.fn.isdirectory(static_dir_path) == 1 and file_exists(user_original_mermaid_path) then
        vim.notify(
          "前回、mermaid.js が差し替えられたまま終了したため、純正に戻します。",
          vim.log.levels.WARN
        )
        _G._markdown_preview_mermaid_is_user_version = true
        _G.SwitchMermaidVersion(false)
      else
        -- プラグイン側のフォルダが不完全な状態では復元できないため、マーカーを残して保留する
        vim.notify(
          "mermaid.js の復元が必要ですが、プラグイン側のファイルが揃っていないため保留します。",
          vim.log.levels.WARN
        )
      end
    end
  end,
  config = function()
    vim.keymap.set("n", "<leader>md", function()
      -- mkdp#util#toggle_preview() を呼び出す
      -- この関数はバッファローカル変数 b:MarkdownPreviewToggleBool を見て動作を切り替える
      local is_currently_active
      if vim.b.MarkdownPreviewToggleBool == nil or vim.b.MarkdownPreviewToggleBool == 0 then
        is_currently_active = false -- これからアクティブにする
      else
        is_currently_active = true -- これから非アクティブにする
      end

      if not is_currently_active then -- これからプレビューを開始する場合
        if not _G.SwitchMermaidVersion(true) then -- true: 新しいJSにスワップ
          vim.notify("Failed to switch to user's mermaid.js. Preview not started.", vim.log.levels.ERROR)
          return -- スワップに失敗したらプレビューを開始しない
        end
      end

      -- プラグインのトグル関数を呼び出す
      vim.fn["mkdp#util#toggle_preview"]()

      -- トグル後の状態でJSを元に戻すか判断
      -- mkdp#util#toggle_preview() の実行後、b:MarkdownPreviewToggleBool が更新されている
      if vim.b.MarkdownPreviewToggleBool == 0 and _G._markdown_preview_mermaid_is_user_version then
        -- プレビューが停止され (b:MarkdownPreviewToggleBool が 0 になった)、
        -- かつユーザー版JSがアクティブだった場合、オリジナルに戻す
        _G.SwitchMermaidVersion(false)
      end
    end, { desc = "Toggle Markdown Preview (with custom mermaid.js)" })
  end,
}
