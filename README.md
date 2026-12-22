# nvim-config

AI 駆動（仕様駆動）開発のための Neovim + Ghostty + tmux 環境。

人間は仕様・ループ・評価基準の設計者で、コードを書くのは主にエージェント。
だからこのエディタは「書く」より **読む・判断する・エージェントの舵を切る** ことに特化している。
前提となる考え方は [docs/00-dna.md](docs/00-dna.md) にある。

## はじめる

```bash
bash setup.sh
```

`setup.sh` が行うこと（確認つき）:

1. `~/.config/nvim`・`~/.tmux.conf`・`~/.config/ghostty/config` をこのリポジトリにリンク（既存はバックアップ）
2. シェルに `v` と `ws` を登録
3. 依存ツールを brew / npm で導入（ripgrep, fd, fzf, lazygit, gh, tree-sitter, ImageMagick, mermaid-cli, Ghostty など）
4. プラグイン・treesitter パーサーを一括インストール

その後 Ghostty を開き、`ws` でプロジェクトを選ぶ。**慣れるまでは `<Space>L` のレッスンから。**

Ghosttyだけを更新する場合は `bash setup.sh --upgrade-ghostty`（Homebrew管理の既存インストールが対象）。確認だけなら `bash setup.sh --check-ghostty`。通常のセットアップではプラグインを `lazy-lock.json` の版に復元し、更新操作とは分ける。

## 学ぶ

| 入口 | 内容 |
|------|------|
| `<Space>L` / `:Lesson` | 手を動かすレッスン 12 本（Ghostty → 生き残る → 文法 → … → vimmer の習慣）。進捗つき |
| `<Space>H` / `:help nvim-config` | この環境のチートシート |
| `<Space>` を押して待つ | 次に押せるキーの一覧（which-key） |
| `:Tutor` / `:VimBeGood` | 公式チュートリアル / 練習用のミニゲーム |
| [docs/05-learning-path.md](docs/05-learning-path.md) | 学び直しのロードマップ |

## 1 日のループ

```mermaid
flowchart LR
  T[引き継ぎ<br/>Space st] --> S[仕様<br/>Space ss]
  S --> C[Claude<br/>Space ac]
  C --> V[停止条件<br/>Space vv]
  V -- red --> C
  V -- green --> R[続きの差分<br/>Space gn]
  R -- "指摘 Space gC" --> C
  R --> T
```

複数の Claude を並走させ、`<Space>aw` で自分を待っている所へ移る。差分は前回見た続きから読み、行に付けた指摘をそのまま担当へ返す。

使い方は [運用ガイド](docs/06-operations.md)、キーの一覧は `:help nvim-config`。

## シェルコマンド

| コマンド | 機能 |
|---------|------|
| `v` | `nvim` |
| `ws` | fzf でプロジェクトを選び、新しいウィンドウで tmux + Neovim を開く。**実行した端末アプリ（Ghostty / Terminal.app）で開く**。プロジェクトごとにステータスバーの色が変わる |

`ws` のオプション: `ws <dir>`（選択を省略）、`WS_TERMINAL=ghostty|terminal`（端末を指定）、`WS_SWITCH=1`（tmux 内で今のウィンドウのまま切り替え）、`WS_DRY_RUN=1`（実行せずに表示）。

## 構成

役割分担は **Ghostty = 画面、tmux = 裏方（セッション維持だけ）、Neovim = 分割・Claude を含むすべて**（[ADR-0003](docs/adr/0003-multiplexer-strategy.md)）。

ファイルの置き場所は [docs/03-architecture.md](docs/03-architecture.md)、プラグインの選定理由は [ADR-0004](docs/adr/0004-plugin-selection-2026.md)、文書の索引は [docs/README.md](docs/README.md)。

## 変更するとき

この設定もループで育てる。

1. 要求を [docs/02-requirements.md](docs/02-requirements.md) に書く
2. 実装する（Claude に任せてよい）
3. `make check`（Neovim 内なら `<Space>vc`）が green になったら完了。出力末尾の `tree:` 行が検証した内容を示す
4. プラグインの入れ替えなどの判断は [docs/adr/](docs/adr/) に残し、[docs/tasks.md](docs/tasks.md) を更新する

プラグインの更新手順は [運用ガイド](docs/06-operations.md)。
