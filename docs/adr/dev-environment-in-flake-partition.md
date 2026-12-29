---
id: "ADR-3b67833d-e7ef-4ba0-a005-570392ecde66"
type: adr
name: "開発環境と CI シェルを dev/flake-module.nix に置き、partition で分ける"
description: "開発環境・CI シェル・契約テストの check を dev/flake-module.nix に置き、flake-parts の partition でルートの flake に統合する"
section: ci-release-docs
status: stable
origin: "ルートの flake が inputs を持たなくなり、dev/flake.nix の follows が成り立たなくなったこと（2026-12-29）。[CI シェルは dev/flake.nix に公開する](ci-shell-in-dev-flake.md) を書き直した"
justifies:
  - "INF-d1230e1f-8ba8-49d8-8386-409bfbb7dd27"
supersedes:
  - "ADR-b07bbe19-b8a7-4401-98b0-5ccaf798ad05"
references:
  - "ADR-fe30e500-d6d4-472f-9420-35f15b999240"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T18:25:15+09:00"
---
# 開発環境と CI シェルを dev/flake-module.nix に置き、partition で分ける

- ステータス: stable
- 日付: 2026-12-29
- 関連: [flake の依存を tack で固定し、flake の inputs を持たない](flake-dependencies-pinned-with-tack.md)
- 起点: ルートの flake が inputs を持たなくなり、dev/flake.nix の follows が成り立たなくなったこと（2026-12-29）。[CI シェルは dev/flake.nix に公開する](ci-shell-in-dev-flake.md) を書き直した

## 背景

CI の E2E ハーネスは、layat・git・jq・`outturn-validate` などのツールを必要とする。これらをジョブ
ごとに用意すると、手元の開発環境と版がずれうる。

開発用の環境は別の flake の `dev/flake.nix` に分け、nixpkgs と flake-parts はルートの flake の input に
`follows` で揃えていた。ルートの flake が inputs を持たなくなると、この `follows` は成り立たない。

## 決定

開発環境の出力を `dev/flake-module.nix` に書き、flake-parts の partitions でルートの flake に統合する。
`devShells`・`layat`・`checks` の 3 つを dev の partition から出す。

CI 用の devShell `ci` もここに置き、E2E ハーネスが使うツールだけを入れた最小の環境を提供する。
CI はハーネスを `nix develop .#ci -c <cmd>` で実行する。

CI のジョブ構成は [CI パイプライン（flake check の os×system マトリクスと E2E ジョブ）](../infrastructure/ci-pipeline.md) に置く。

## 根拠

CI と手元が同じ flake からツールを得るので、版がずれない。pin も 1 か所で済む。

partition に分ければ、`packages`・`lib`・モジュールの評価では開発だけで使う依存を取得しない。
`dev/tests/` の契約テストは、ルートの `nix flake check` だけで実行できるようになる。

## 棄却した代替案

### dev/flake.nix を別の flake のまま残す

コマンドは変わらないが、`dev/` にも tack の pin を持つことになり、同じ nixpkgs を 2 か所で揃える
必要がある。

### partition に分けずルートの flake に直接書く

構成は単純になるが、開発だけで使う依存と成果物の境界がファイルの上で見えなくなる。
