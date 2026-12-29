---
id: "ADR-4d705e8c-dc00-48e8-9b10-320a4d20f420"
type: adr
name: "main へのマージに macOS を除くテストの成功を必須にする"
description: "main の ruleset で e2e と Linux 2 環境の flake check を必須にし、macOS の flake check は PR ごとに実行するが必須にしない"
section: ci-release-docs
status: stable
origin: "macOS のランナーが待ちになることが多いため必須から外す判断（2026-12-29）。[main へのマージにテストの成功を必須にする](tests-required-for-merge.md) を書き直した"
justifies:
  - "INF-8b97573f-d4d6-4abf-85e2-d859afbd96c6"
  - "QA-a5f7f088-a459-4bb2-9674-82b1a4a52053"
supersedes:
  - "ADR-bff01b65-ddb8-46ce-8ffe-ed33ad354511"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T17:07:30+09:00"
---
# main へのマージに macOS を除くテストの成功を必須にする

- ステータス: stable
- 日付: 2026-12-29
- 起点: macOS のランナーが待ちになることが多いため必須から外す判断（2026-12-29）。[main へのマージにテストの成功を必須にする](tests-required-for-merge.md) を書き直した

## 背景

PR では flake check の 3 環境の matrix と E2E が実行される。ruleset で成功を必須にしなければ、テストが
失敗していても main へマージできる。

一方、GitHub Actions の macOS のランナーは割り当て待ちになることが多い。macOS の check も必須に
すると、ほかの check が全て成功していても、macOS のランナーが空くまでマージできない。

## 決定

main の ruleset で、`e2e` と、x86_64-linux・aarch64-linux の flake check を required status check に
する。macOS（aarch64-darwin）の flake check は PR ごとに実行するが、必須にしない。

bypass を許さず、owner も PR を経由し、必須のテストが
成功しなければマージできない。ブランチの up-to-date は強制せず、レビューの承認も
要求しない。

必須にする check 名と ruleset の設定は [マージの条件（main の ruleset と required status checks）](../infrastructure/merge-gate.md) に置く。

## 根拠

運用ルールを技術的な強制に置き換えると、誤ったマージを構造的に防げる。必須の check を Linux の
ランナーで動くものに絞れば、その強制を保ったまま、macOS のランナーを待たずにマージできる。

macOS だけで起きる失敗はマージの前に止められなくなる。check は PR ごとに実行し続けるので、
失敗は PR の check の一覧に残り、マージの後でも気づける。

個人で運用していて PR が多くないうちは、up-to-date を強制して CI を再実行させるコストの方が大きい。
承認者の居ない個人運用で承認を待たせない。

## 棄却した代替案

### macOS の flake check も必須にする

macOS に固有の失敗もマージの前に止められるが、ランナーの割り当て待ちがそのままマージの待ちになる。

### macOS の flake check を PR で実行しない

待ちは無くなるが、macOS に固有の評価・ビルドの失敗に気づく機会が無くなる。

### 運用ルールだけで済ませる

強制力が無く、誤ったマージを防げない。

### 旧来の branch protection を使う

ruleset はその後継で、表現力が高く、GitHub も推奨している。

### 成否を集約するジョブを 1 つだけ必須にする

必須にする check 名は 1 つで済むが、集約ジョブの実装が要る。matrix の個々の成否も ruleset から
見えにくくなる。
