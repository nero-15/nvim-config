# AGENTS.md — nvim-config

エージェントと人が最初に読む、規則の芯。各行の本文はリンク先が正で、ここには一行ずつだけ置く。

## 何のリポジトリか

AI 駆動（仕様駆動）開発のための Neovim + Ghostty + tmux 環境。人は仕様・ループ・評価基準の設計者で、
エディタの主用途は「書く」より「読む・判断する・エージェントの舵を切る」。理由は [docs/00-dna.md](docs/00-dna.md)、文書の入口は [docs/README.md](docs/README.md)。

前提: Neovim 0.12+（`vim.lsp.config` / `vim.lsp.enable`）、lazy.nvim（`lazy-lock.json` で固定）、tmux 3.6+、macOS、zsh。

## 判断の順（五原則）

**美しい → 一か所 → 最短 → 最速 → 低コスト。** ぶつかったら上が勝つ。この環境での意味は [docs/00-dna.md](docs/00-dna.md#判断の順五原則)。

## 作業の決まり

- 変更は [docs/02-requirements.md](docs/02-requirements.md) の要求 ID（`R-xx`）に紐づける。
- 文書を足す・直す前に [docs/README.md](docs/README.md) の「書く場所」で置き場所を決める。同じ決まりを二か所に書かない。
- プラグインの採用・廃止・大きな方針変更は、先に [docs/adr/](docs/README.md#判断の履歴adr) に理由を書く。
- ファイルの置き場所は [docs/03-architecture.md](docs/03-architecture.md)。`docs/` は設計書、`doc/` は `:help nvim-config`。混同しない。
- 新しいキーは which-key のグループに入れて `desc` を付け、[docs/05-learning-path.md](docs/05-learning-path.md) から辿れるようにする。Leader は `<Space>`、`<leader>a` は AI 用。
- 外部ツールが無くてもエラーを出さない（`vim.fn.executable` で確かめてから使う）。
- ユーザーの `~/.zshrc` や `~/.tmux.conf` は `setup.sh` を経由せずに書き換えない。

## 停止条件（機械が判定する）

- `make check` が green であること。中身は [docs/04-verification.md](docs/04-verification.md)。
- 完了の報告には、green と出力末尾の `tree:` 行（検証した作業木の内容の ID）をセットで示す。赤や未検証で終える場合は、その事実と理由を書く。
- 版は `make tree-id` で照合する。HEAD の SHA は未コミットの変更を区別しない。

## 役割と並列

- Planner → Maker（衝突の解消も担当）→ 編集しない Checker → 統括の公開。差し戻しは Maker へ。自分の書いたものを自分で承認しない。
- 並列にするのは、互いの出力を待たず、書き込み先も重ならない仕事だけ。
- PR コメントなど外部への送信は、ユーザーが明示した場合だけ。
- 作業パケット・同じ版の確認・ハーネスの限界は [docs/01-dev-loop.md](docs/01-dev-loop.md)。

## 引き継ぎ

[docs/tasks.md](docs/tasks.md) を開始時に読み、終了時に更新する。50 行以内に保ち、経緯は Git 履歴へ任せる。
