# tasks — 現在の状態と次の一手

セッション開始時に読み、終了時に更新する。**50 行以内に保つ**（`CLAUDE.md` から毎回読み込まれる）。
終わった作業の経緯は Git 履歴に任せ、ここには「いま」と「次」だけを書く。決まりは [01](01-dev-loop.md)、合否は [04](04-verification.md)。

## 現在（2026-12-22）

- Ghostty 1.4.0 が表示、tmux がセッション保持、Neovim 0.12.5 が分割・仕様閲覧・Claude の操作を担当する。
- 並走する Claude の状態が見え（R-14）、版は tree ID で特定する（R-15、[ADR-0007](adr/0007-agent-signals-and-tree-id.md)）。Esc での中断と API エラーも状態に出る。
- **レビューが続きから読める**（R-18、[ADR-0008](adr/0008-review-loop-and-fast-checks.md)）。`<Space>gn` で前回からの差分、`<Space>gc` で行に指摘、`<Space>gC` でその worktree の Claude へ渡す。
- **worktree の衝突が統合前に分かる**（R-19）。`<Space>gw` の一覧に `⚠ 衝突: 相手` が出る。
- **検証は同時に回す**（R-23）。検査は減らしていない。時間は端末の混み具合で変わる。
- エクスプローラーはドットファイルと Git が無視するファイルも出す（R-16）。薄い色が「無視されている」の印で、`I` で隠せる。
- 判断の順は五原則（[DNA](00-dna.md)）。規則の芯は `AGENTS.md` に一本化し、`CLAUDE.md` はそれを読み込む。

## Neovim 0.13 へ上げる条件

**0.13.0 は見送る。0.13.1 が出たら上げる。** 0.13.0 は Markdown の装飾（conceal と virt_lines）の表示中に落ちる（[#43228](https://github.com/neovim/neovim/issues/43228)）。この環境の実設定では再現していないが、使い方の条件が重なる。修正は release-0.13 に入り済み。上げるときに行うこと:

- [ ] `mini.ai`・`gitsigns`・`oil`・`snacks` を更新する。`nvim-treesitter` は 0.13 必須になっていないか先に確かめる。
- [ ] 標準の `autoread` が変更を監視するので、`autocmds.lua` の 1 秒ごとの確認をやめる（R-08）。
- [ ] `vim.hl.on_yank` を `vim.hl.hl_op` に替える。`Q`（multicursor）の解除キー `<C-l>` とウィンドウ移動の衝突を決める。
- [ ] `:detach!` で Claude を動かしたまま戻れるか試す。戻れるなら tmux を外せるので ADR-0003 を見直す。

tmux 3.8a は今の `tmux.conf` のまま読めるが、急ぐ理由は無い。切り替えには tmux サーバーの再起動が要る。

## 未確認（人が実画面で見る）

- [ ] 実 Claude とのレビューの往復（`gn` → `gc` → `gC` → 修正 → `gn`）が手に馴染むか（R-18）。
- [ ] Esc で止めると待機に戻り、質問で止まると `!` と通知が出て、`<Space>aw` で移れる（R-14）。
- [ ] `<Space>aW` で作った worktree が `<Space>gw` に並び、`<Space>al` の `<C-d>` でレビューできる。その worktree の Claude へ指摘が届く（R-05、R-18）。
- [ ] 実 Claude の選択・コピーと会話の再開（R-09）。
- [ ] Neovim にフォーカスが無いとき、macOS の通知センターに出る。うるさければ `<Space>tA` で切る。
- [ ] Stop ゲートが実セッションで一度だけ検証を促し、二度目は終了できる（R-15）。
- [ ] Ghostty 上で Mermaid のインライン表示、スクロール、サイズ変更（R-02）。
- [ ] 保存した audit workflow を実 Runtime で実行する（mock 検査と区別して記録する）。

## 次の一手

- [ ] `claudecode.nvim` を単独で更新する（固定版が 251 コミット古い）。ほかの変更と混ぜない。
- [ ] 並走と新しいレビューを他のプロジェクトで使い、困りごとを記録する。tree ID と Stop ゲートの持ち出しもそこで判断する。
- [ ] codediff は初回に監視用の実行ファイルを GitHub から自動で取得する。R-22 の観点で許すか決める（止めるなら `CODEDIFF_WATCHER_NO_AUTO_INSTALL=1`）。
- [ ] まれな穴を二つ直す（`lua/workflow/review.lua`、R-18）。記録した起点が `git gc` で消えた後の `:ReviewNew!` が見た位置を進めすぎる。送り先を選ぶ間に足した指摘が消える。
