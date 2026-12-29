---
id: "ADR-170c6aea-ab59-4dcc-b534-1a6addb0857b"
type: adr
name: "対応する system を 3 つにし、flake check をその全てで回す"
description: "flake の systems を x86_64-linux・aarch64-linux・aarch64-darwin の 3 つにし、CI の flake check を同じ 3 環境の matrix で回す"
section: ci-release-docs
status: stable
origin: "nixpkgs 26.11 が x86_64-darwin のサポートを終えたこと（2026-12-29）。[flake check を 3 環境の os×system matrix で回す](flake-check-os-system-matrix.md) を書き直した"
justifies:
  - "INF-d1230e1f-8ba8-49d8-8386-409bfbb7dd27"
supersedes:
  - "ADR-f2e72cfa-f46e-46b7-9d50-a98d60d8980f"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T19:06:49+09:00"
---
# 対応する system を 3 つにし、flake check をその全てで回す

- ステータス: stable
- 日付: 2026-12-29
- 起点: nixpkgs 26.11 が x86_64-darwin のサポートを終えたこと（2026-12-29）。[flake check を 3 環境の os×system matrix で回す](flake-check-os-system-matrix.md) を書き直した

## 背景

lib のテストと engine の Go の静的解析は `nix flake check` に集約してある。どの system の上で
flake check を実行するかを決める必要がある。

flake は x86_64-darwin も定義し、CI の対象からだけ外していた。nixpkgs 26.11 が x86_64-darwin の
サポートを終えたため、layat が固定している nixpkgs では、この system の出力を評価できない。

## 決定

flake の `systems` を x86_64-linux・aarch64-linux・aarch64-darwin の 3 つにし、x86_64-darwin を外す。
テンプレートが並べる system も同じ 3 つにする。

`nix flake check -L` を、この 3 環境の os×system matrix で実行する。

ランナーと system の対応は [CI パイプライン（flake check の os×system マトリクスと E2E ジョブ）](../infrastructure/ci-pipeline.md) に置く。

## 根拠

「非 NixOS でも nix さえあれば動く」という主張は、Linux と macOS、x86 と arm の差で崩れうる。
サポートする全ての system で flake check を回すのが、評価やビルドの差による回帰を防ぐ最小の
保険になる。

評価に失敗する出力を残しても、利用者は使えない。定義から外せば、flake が出す system と CI で検証する
system が一致し、`nix flake check --all-systems` も通る。

## 棄却した代替案

### `ubuntu-latest` の 1 環境だけで回す

aarch64 や darwin に固有の評価・ビルドの回帰を検出できない。

### x86_64-darwin だけ nixpkgs 26.05 で評価する

26.05 のセキュリティ修正は 2026 年末で終わる。nixpkgs の pin が 1 つ増え、GitHub ホストの標準ランナーも
乏しいので、CI で検証できない。
