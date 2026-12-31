---
id: "ADR-64494f8c-2af9-4b1d-a1fd-d7bd3beb2556"
type: adr
name: "tack の利用側から layat の pin を上書きできるようにする"
description: "layat の pin を recomposable にし、tack で layat を固定する利用側の follows と omit_inputs を受け取る"
section: ci-release-docs
status: stable
origin: "tack の利用側で、上書きが届かないことを知らせる trace が評価のたびに出ること（2026-12-31）"
justifies:
  - "DSG-1361df1a-31c4-46ed-a6ce-92938f94ac02"
references:
  - "ADR-fe30e500-d6d4-472f-9420-35f15b999240"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-31T12:44:54+09:00"
---
# tack の利用側から layat の pin を上書きできるようにする

- ステータス: stable
- 日付: 2026-12-31
- 関連: [flake の依存を tack で固定し、flake の inputs を持たない](flake-dependencies-pinned-with-tack.md)
- 起点: tack の利用側で、上書きが届かないことを知らせる trace が評価のたびに出ること（2026-12-31）

## 背景

tack で layat を固定するリポジトリは、`follows`・`all_follow`・`omit_inputs` で layat の pin を上書き・省略できる。
ただし tack がそれを渡すのは、layat の `.tack/pins.toml` に `recomposable = true` があるときだけになる。
無い場合は上書きを捨て、評価のたびに trace で知らせる。

## 決定

`.tack/pins.toml` の `[tack]` に `recomposable = true` を書く。`flake.nix` の outputs は `tackOverrides` を受け取り、
`.tack` の resolver へ `overrides` として渡す。この 2 つは必ず組で持つ。

## 根拠

利用側の指定が layat の pin まで届き、trace も出なくなる。上書きしない利用側と、layat を通常の flake の
input として使う利用側の評価結果は変わらない。

代わりに、利用側が nixpkgs を上書きすると、layat の CLI はその nixpkgs でビルドされる。キャッシュに投入した
store path と一致しなくなるので、利用側でのビルドが要る。

## 棄却した代替案

### recomposable = true だけを書く

trace は消えるが、`flake.nix` が `tackOverrides` を使わないため、上書きは利用側に知らされないまま捨てられる。

### 利用側で上書きの対象から layat を外す

layat を変えずに済むが、利用側ごとに除外の設定が要り、layat の pin を揃えることもできない。
