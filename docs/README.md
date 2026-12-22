# docs — nvim-config の設計と運用

一つの文書は一つの問いに答える。同じ決まりを二か所に書かず、他の文書からはリンクする。
このディレクトリは Neovim の設定として読まれない（`:help nvim-config` は単数形の `doc/`）。

## 正本 — いまの決まり

| 知りたいこと | 文書 |
|---|---|
| なぜこの環境か・迷ったときの判断の順（五原則） | [00. DNA](00-dna.md) |
| どう進めるか（役割・同じ版・ハーネス） | [01. 開発ループ](01-dev-loop.md) |
| 何を満たすか（要求 ID と受け入れ条件） | [02. 要求仕様](02-requirements.md) |
| どこに何があるか | [03. 構成](03-architecture.md) |
| 何で完了とするか | [04. 検証](04-verification.md) |
| キー操作をどの順で覚えるか | [05. 学習ロードマップ](05-learning-path.md) |
| 日々どう使うか・困ったとき | [06. 運用ガイド](06-operations.md) |
| いまの状態と次の一手 | [tasks](tasks.md) |

## 書く場所

迷ったらこの表で決める。該当する文書が無い内容は、まず既存の文書に節を足せないかを考える。

| 書きたいこと | 場所 | 書かないこと |
|---|---|---|
| エージェントに毎回守らせる規則の芯 | 直下の `AGENTS.md`（一行ずつ。Claude Code だけのことは `CLAUDE.md`） | 規則の本文（01〜06 へ） |
| 新しい要求・受け入れ条件 | 02 | 実装の手順 |
| 役割・受け渡し・ハーネスの決まり | 01 | キーの一覧（06 へ） |
| ファイルの置き場所・コマンドと実装の対応 | 03 | 使い方 |
| 検査の追加・合否の基準・未確認の範囲 | 04 | 進捗 |
| 覚える順番に並べたキー | 05（which-key と `doc/nvim-config.txt` にも載せる） | 運用上の注意（06 へ） |
| 使い方・運用上の注意・再起動の単位 | 06 | 採用理由（ADR へ） |
| 採用・廃止・大きな方針変更の理由 | [adr/](adr/) | 現行の手順（01・06 へ） |
| 進捗・未確認・次の一手 | tasks（短く保つ。経緯は Git 履歴） | 完了した作業の記録 |
| 調査・レビューなど、ある時点の記録 | commit の本文か issue。結論は ADR へ | docs に残さない（役目を終えた文書は消す。Git 履歴で読める） |
| 概念を学ぶ教材 | [guides/](guides/) | 現行の手順 |

`make doc-links-check`（V-9）が、ファイルリンク切れと、この索引から辿れない文書を検出する。節アンカーと外部 URL は検査しない。

## 判断の履歴（ADR）

採用時の理由を残す。現行の手順は上の正本を見る。

| ADR | 題 | 状態 |
|---|---|---|
| [0001](adr/0001-docs-as-dna.md) | DNA と仕様を docs に置く | Accepted |
| [0002](adr/0002-terminal-and-image-protocol.md) | Ghostty と画像表示を採用 | Accepted。端末更新方針は 0005 へ |
| [0003](adr/0003-multiplexer-strategy.md) | Neovim が分割、tmux がセッション保持を担当 | Accepted |
| [0004](adr/0004-plugin-selection-2026.md) | 2026 年 9 月のプラグイン選定 | Accepted |
| [0005](adr/0005-ghostty-1.4-and-workflow.md) | Ghostty 1.4 と再現可能な環境更新 | Accepted |
| [0006](adr/0006-execution-graph.md) | 実行グラフ、役割と同じ版の証拠 | Accepted。版の特定方法は 0007 が更新 |
| [0007](adr/0007-agent-signals-and-tree-id.md) | Claude の状態通知と、内容で版を特定する検証記録 | Accepted。中断・エラーの状態は 0008 が追加 |
| [0008](adr/0008-review-loop-and-fast-checks.md) | 続きから読むレビュー・衝突予報・同時に回す検証 | Accepted |

## 教材

書かれた時点の内容で、現在の決まりではない。本文の「現在」「未実装」「提案」は作成時点を指す。

| 資料 | 用途・時点 |
|---|---|
| [入門 HTML](guides/agent-engineering-beginner.html) | ハーネス・ループ・グラフを一つの例で理解する。2026-10-28 作成 |
| [実務 HTML](guides/agent-engineering-practical.html) | 分岐・合流・差し戻し・状態・受け渡しを理解する。2026-10-28 作成 |
