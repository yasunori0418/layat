---
id: "QA-a5f7f088-a459-4bb2-9674-82b1a4a52053"
type: quality
name: "マージ前の自動検証を必須にし、プラットフォーム差が出る層は全プラットフォームで通す"
status: stable
derives_from:
  - "SOL-9fcd1d6e-6204-42e6-92bb-1faf966f0b3e"
specification: |
  Every change to `main` SHALL be verified automatically before it is merged. The test
  layers whose behaviour varies by platform — nix evaluation and build among them — SHALL
  be verified on every platform the project declares as verified in CI, and the layers that
  do not SHALL be verified on at least one such platform. Passing that verification SHALL
  be a technical precondition of merging rather than a rule contributors are asked to
  follow, and no participant SHALL be able to bypass it. A platform whose CI runners are
  prone to long queueing MAY be left out of that precondition, but the platform-dependent
  layers SHALL still be verified on it for every pull request, and at least one other
  platform SHALL remain in the precondition for those layers. A change that does not affect the
  verified sources MAY skip the verification work itself, but SHALL NOT thereby become
  unmergeable.
specification_ja: |
  main へのすべての変更は、マージ前に自動的に検証されなければならない。振る舞いが
  プラットフォームによって変わるテスト層（nix の評価とビルドはこれにあたる）は、
  プロジェクトが CI での検証対象として宣言する全プラットフォーム上で検証されなければ
  ならず、そうでない層は、そのうち少なくとも 1 つのプラットフォーム上で検証されなければ
  ならない。検証の成功は、参加者に遵守を求める運用ルールではなくマージの技術的な必須条件で
  なければならず、いかなる参加者もこれを迂回できてはならない。CI のランナーが長い割り当て待ちに
  なりやすいプラットフォームは、この必須条件から外してもよい。ただし、プラットフォームによって
  変わる層の検証はそのプラットフォームでも PR ごとに実行しなければならず、それらの層について
  少なくとも 1 つの別のプラットフォームを必須条件に残さなければならない。検証対象のソースに影響しない
  変更は検証の実行自体を省いてもよいが、それによってマージ不能になってはならない。
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T18:25:09+09:00"
---
# マージ前の自動検証を必須にし、プラットフォーム差が出る層は全プラットフォームで通す

## 仕様

layat は複数の OS / system で動くことを主張するツールであり、その主張は「手元の 1 環境で
通った」では裏づけられない。マージ前の自動検証を必須にし、プラットフォーム差が影響する層は
全プラットフォームで通す。

**全プラットフォームを要求する範囲を層ごとに分ける**のが要点になる。振る舞いが OS / system で
変わる層（nix の評価・ビルド）は全環境で通さなければ主張の裏づけにならないが、そうでない層まで
全環境へ広げるのは検証時間を払うだけで得るものが無い。どの層がどちらかは実装が決めるため、
規範は分岐の存在だけを固定して割り当ては基盤（INF）へ委ねる。

必須化を**技術的な条件**として課す点も同様に要点になる。「main へ直接コミットしない」
「PR 経由でマージする」といった運用ルールは、テストが失敗していてもマージできる状態を残す。
方針として求めるのはその状態を塞ぐことであり、bypass の余地を残さないことを含む。

必須条件から外せるのは、CI のランナーが長い割り当て待ちになりやすいプラットフォームに限る。待ちが
そのままマージの待ちになるのを避けるためで、検証そのものは省かない。外したプラットフォームに
固有の失敗はマージの前に止められないため、必須条件に別のプラットフォームを残す。どれを外すかは
[マージの条件（main の ruleset と required status checks）](../infrastructure/merge-gate.md) が持つ。

検証対象のソースに影響しない変更（ドキュメントのみの変更など）まで検証を実走させる必要はない。
ただし「実走を省く」ことが「マージできなくなる」に転化してはならない — 省略の手段はこの制約と
両立するものに限られる。

「検証対象として宣言するプラットフォーム」の実体は [CI パイプライン（flake check の os×system マトリクスと E2E ジョブ）](../infrastructure/ci-pipeline.md) が持つ。これは `flake.nix` の
`perSystem` が定義する system の集合とは一致せず、**CI で検証すると宣言した範囲**を指す。各
テストレベルの範囲・アプローチも本 item は規定せず、何をどこまでテストするかは test_plan
（`docs/test-plan/`）が、実装形は design が持つ。

## 出典

[CI の nix インストーラは cryoflow 踏襲](../adr/ci-nix-installer-cryoflow.md)、[開発環境と CI シェルを dev/flake-module.nix に置き、partition で分ける](../adr/dev-environment-in-flake-partition.md)、
[テストを sandbox 可否で flake check と E2E に分ける](../adr/test-strategy-layers.md)、[キャッシュは 3 system の matrix ビルドで投入する](../adr/ci-cache-via-matrix-build.md)、
[flake check を 3 環境の os×system matrix で回す](../adr/flake-check-os-system-matrix.md)、[テスト系の CI を pull_request と workflow_dispatch で起動する](../adr/ci-triggers-pull-request-and-dispatch.md)、
[変更検出で nix を回さない PR の必須の確認を skip で通す](../adr/change-detection-gates-ci-jobs.md)、[Go の静的解析を CGO_ENABLED=0 で行う](../adr/go-checks-without-cgo.md)、
[main へのマージに macOS を除くテストの成功を必須にする](../adr/non-macos-tests-required-for-merge.md)、[main への直接 push を ruleset で禁じる](../adr/no-direct-push-to-main.md) が置いた方針を、
基盤（INF）から分離して
quality item として立てたもの。具体的なジョブ構成・check 名・ruleset の設定は上記 INF が持つ。
