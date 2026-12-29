---
id: "ADR-fe30e500-d6d4-472f-9420-35f15b999240"
type: adr
name: "flake の依存を tack で固定し、flake の inputs を持たない"
description: "flake の依存を .tack/ の pin で管理し、flake.nix から inputs と flake.lock を無くす"
section: ci-release-docs
status: stable
origin: "outturn の tack への移行（https://github.com/yasunori0418/outturn/pull/88）に合わせる判断（2026-12-29）"
justifies:
  - "DSG-1361df1a-31c4-46ed-a6ce-92938f94ac02"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T18:25:13+09:00"
---
# flake の依存を tack で固定し、flake の inputs を持たない

- ステータス: stable
- 日付: 2026-12-29
- 起点: outturn の tack への移行（https://github.com/yasunori0418/outturn/pull/88）に合わせる判断（2026-12-29）

## 背景

依存はルートの `flake.nix` と `dev/flake.nix` の `inputs` に宣言し、2 つの `flake.lock` で固定していた。
`dev/flake.lock` はルートの依存も重複して持つため、更新のたびに 2 つの lock を揃える必要があった。

layat を開発環境で使う outturn は、依存の管理を [tack](https://github.com/manic-systems/tack) へ移した。
layat は outturn を開発環境で使うので、2 つのリポジトリは互いを固定し合う関係にある。

## 決定

依存は `.tack/pins.toml` に宣言し、`.tack/pins.lock.json` で固定する。`flake.nix` は `inputs` を持たず、
`.tack` を import した結果を `inputs` という名前で flake-parts へ渡す。更新は `tack update` で行う。

利用側の `follows` を受けるための空の `inputs` は宣言しない。`checks.nix-unit` にはネットワークを許可する。

## 根拠

宣言と lock が 1 か所にまとまり、同じ依存を 2 つの lock で揃える手間が無くなる。outturn と更新の手順も揃う。

利用側の flake.lock には layat の依存が載らなくなる。layat の CLI は layat が固定した nixpkgs で
ビルドされるので、キャッシュに投入した store path と一致する。

代わりに次の 2 つを受け入れる。

- 利用側が `inputs.layat.inputs.nixpkgs.follows` を書いても効かず、存在しない input への警告が出る。
  利用側の nixpkgs と揃わないため、取得する nixpkgs が増えることがある
- `checks.nix-unit` は sandbox の中で flake を評価し直す。依存を `--override-input` で渡せないので、
  pin の取得にネットワークが要る

## 棄却した代替案

### flake の inputs と flake.lock を使い続ける

利用側の `follows` は効き続けるが、2 つの lock を揃える手間が残り、outturn と管理の方法が分かれる。

### 空の input を宣言して利用側の follows を受ける

`follows` の宛先だけを `flake.nix` に残し、上書きが無ければ tack の pin を使う方法。利用側の
`follows` は効くが、依存の名前を `flake.nix` と `.tack/pins.toml` の両方に書くことになり、
`flake.lock` も残る。
