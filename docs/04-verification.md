# 04. 検証（停止条件）

nvim-config の変更が「完了」と言える条件。エージェントがこのリポジトリを変更するときも、これが green になるまでループする。
検査の内容・範囲の正本。役割と差し戻しは [01-dev-loop.md](01-dev-loop.md)、キーとログの見方は [06-operations.md](06-operations.md)。

## 反復と節目

| 場面 | エディタ | 選ぶコマンド |
|---|---|---|
| 日々の反復 | `:Check` / `<Space>vc` | package.jsonの`scripts.check` → Makefileの`check:` → `scripts/check.sh` |
| 全体の確認 | `:Verify` / `<Space>vv` | package.jsonの`scripts.verify` → Makefileの`verify:` → `scripts/verify.sh` |
| 記録を見る | `:VerifyLog` / `<Space>vl` | 直前の実行。check/verifyのmode・実行元・コマンド・HEAD・tree ID・時刻・終了コード |
| 赤を渡す | `:VerifySend` / `<Space>av` | 直前の赤い結果のログの場所と指示を、メインのClaudeの入力欄へ入れる |

未定義のモードは通知して中止し、もう一方のモードで代用しない。各プロジェクトでcheck/verifyの意味が違うため、そのリポジトリの停止条件を読む。**nvim-config自体は検査が短く、`make check` と `make verify` が同じスクリプトを呼ぶ**。速くするために検査を省かず、独立な検査を同時に回す（下の「同時に回すもの」）。

## 停止条件（machine-judged）

| # | 判定 | コマンド | 合格 |
|---|------|----------|------|
| V-1 | 起動エラーなし | `nvim --headless "+qa" 2>&1` | exit 0 かつ出力が空 |
| V-2 | Lua の構文 | init.lua / lua / plugin / after / ftdetect / scripts の全Luaを `scripts/lua-syntax.lua` が 1 プロセスで検査 | 全件 exit 0 |
| V-3 | プラグイン読み込み | `nvim --headless "+Lazy! load all" "+qa" 2>&1` | exit 0 かつ出力が空 |
| V-4 | 起動時間 | `--startuptime` の `NVIM STARTED` を正常起動3回で計測 | 3件揃い最小値が80ms 以下（[R-20](02-requirements.md)） |
| V-5 | キーマップの衝突 | which-key の `:checkhealth which-key` | 重複の警告なし |
| V-6 | ヘルスチェック | `:checkhealth` | 使っている機能に ERROR なし |
| V-7 | スモークテスト | `nvim --headless -c "luafile scripts/smoke.lua"` | 全件 pass（独自コマンド・特殊ディレクトリ・キーマップ・verify の判定と quickfix・lint の判定） |
| V-8 | シェル関数 | `ws` を `WS_DRY_RUN=1` で同名の別ディレクトリに対して実行 | 別のセッション名になり、同じパスなら同じ名前 |
| V-9 | 文書の入口 | `make doc-links-check` | ファイルリンク切れなし・全docsのmd/htmlがdocs/README.mdから辿れる |
| V-10 | 実行グラフの境界 | `node scripts/graph-tests.mjs` | 役割ガード・版ID・Stopゲート・監査の分岐/版一致/並列数/未確認・失敗処理が合格 |

**V-1〜V-4 と V-7〜V-10 は `make verify`（`bash scripts/verify.sh`）1 本で回る。** Neovim の中からは `<Space>vv`。V-10にはNode.jsが必要（setup.shの依存確認対象）。
V-5・V-6 は人間が `:checkhealth` で確認する。

### 同時に回すもの

- V-1 と V-4 は最初に単独で回す。起動時間は、ほかの検査の負荷で揺れるため。
- V-7 と V-10 は時間の大半を占めるので、残りの検査の裏で同時に回す。V-10 は `--shard=N/2` で二つに分ける（引数なしは全件）。
- V-7 の中では、別プロセスの回帰検査を同時に 4 本まで走らせる。1 本の上限は 90 秒で、ハングだけを拾う。混雑で遅いだけの検査を赤にしない。
- どれか一つでも赤なら全体が赤になる。`scripts/verify-regression.sh` がこれを確かめる。

### 検証した版の証拠

`make check` は末尾に `tree: <ID> (HEAD <短縮SHA>, 未コミット N 件)` を出力する。IDは未コミット・未追跡を含む作業木の内容を表す（[01](01-dev-loop.md#同じ版を確認する)）。**完了の報告には、green とこの `tree:` 行をセットで示す。**

- 検証の開始時と終了時でIDが違えば、結果は一つの版の証拠にならない。その旨を出力し、検証済みの記録を残さない。再実行する。
- green かつ内容が変わらなかったときだけ、`.git/nvim-verify-stamp`（worktreeごと）にIDを記録する。Stopゲートと開始時の文脈がこれを参照する。
- 記録ファイルは書き換えられる。証拠の本体は検証の出力であり、Checkerは自分で `make tree-id` と `make check` を実行して確かめる。
- IDが含まない範囲は [01](01-dev-loop.md#同じ版を確認する) を参照。

V-7 は `scripts/claude-clipboard.lua` も別の clean Neovim で実行する。Claude のコピー出力を模擬して、メイン・追加セッションの両方で長い日本語がコピーされ、tmux の有無にかかわらず Base64 が端末表示へ漏れないことと、resume 引数・IDE 接続用環境変数が維持されることを確認する。実 Claude、OS のクリップボード、稼働中の tmux は操作しない。

`scripts/verify.sh` は実行したcheckoutを一時 `XDG_CONFIG_HOME/nvim` にリンクし、state/cache/logも一時領域へ隔離する。既存のインストール済みプラグインを利用する。V-1/V-3は空出力と終了コード0の両方が必要。V-4は正常に起動した3回分の計測が揃ったときだけ、その最小値を80msと比較する。出力のない異常終了や計測欠落はredになる。

V-7の追加回帰検査:

- `scripts/review-regression.lua`: 前回見たところからの範囲（未追跡・途中のcommit・記録の消失と破損を含む）、差分画面の左右の判定、指摘が対象のworktreeのClaudeだけに未送信で届くこと、衝突予報がworktreeを変えないこと。固定済みのcodediffを使い、ネットワークからは取得しない。
- `scripts/workflow-verify.lua`: 実非同期出力・worktree切替・分割ログ・保存失敗・HEAD変化・実行中の内容変化（tree ID）・ログの保存・Claudeへの受け渡し・実行記録。
- `scripts/agents-regression.lua`: Claudeの起動コマンドとhook定義、通知による状態遷移、並び順・ステータスライン・タブの印、移動と既読、実際のhookスクリプトからNeovimへのRPC（壊れた入力・巨大な入力・不正なslotを含む）。実ClaudeとOSの通知は使わない。
- `scripts/doc-links-regression.lua`: ファイルリンク切れと孤児の拒否、相対リンク・HTML・コード例の扱い。
- `scripts/editor-regression.lua`: 同名Mermaidの並列変換・保存失敗・HTML/スキルの一覧・Go lintの実行ファイル判定。外部変換とブラウザはスタブで、実描画は別途目視する。
- `scripts/verify-regression.sh`: 無出力の異常終了・起動計測欠落・裏で回した検査の赤を検証スクリプト自身が検出すること。作業木の写しで行い、実際の作業木は書き換えない。検証済みの記録は green のときだけ書かれ、赤・検証中の内容変化では書かれないこと。
- `scripts/terminal-tests.sh`: 新規設定ディレクトリ・冪等リンク・Ghostty版判定・既存/未導入プラグイン混在時のlock復元。実プラグインは更新せず、一時Gitリポジトリで確認する。
- `scripts/ws-regression.sh`: bash/zshで同名プロジェクト・既存セッション再利用・特殊文字パスを確認する。専用の一時tmux socketだけを使い、通常のサーバーは操作しない。サンドボックスでsocket作成が禁止される場合は、実行許可のある環境で検査する。

## 人間が確認すること（機械では判定できない）

V-9は外部URLの疎通・節アンカー・文書の意味的な正しさを検査しない。V-10はmock runtimeと一時リポジトリで制御フローを検査するもので、Claudeの実セッションでの監査実行やhook読込を保証しない。Claude用の設定はCodexには自動適用されない。

- 実Claudeでの状態表示。開始・作業中・完了・終了の通知は実セッションで確認済み（2026-11-10、Claude Code 2.1.321）。**許可や質問による「判断待ち」の表示、macOSの通知、実際の画面での見え方**は人が確認する。
- Stopゲートが実セッションで一度だけ検証を促すこと。

- 要求の受け入れ条件のうち、見た目に関わるもの（R-01 の表描画、R-02 の図の表示）。
- 新しく入れたキーマップが手に馴染むか。1 週間使って馴染まなければ ADR を見直す。
