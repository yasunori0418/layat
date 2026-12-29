---
id: "INF-d1230e1f-8ba8-49d8-8386-409bfbb7dd27"
type: infrastructure
name: "CI パイプライン（flake check の os×system マトリクスと E2E ジョブ）"
status: stable
dod:
  - "DOD-01"
  - "DOD-02"
satisfies:
  - "QA-a5f7f088-a459-4bb2-9674-82b1a4a52053"
  - "QA-0d42104c-a3c2-4bd1-9cad-a42d9e5a56a1"
  - "QA-a92341b9-c873-406e-8b70-a64f56d8a7d6"
  - "QA-8c6767e4-dddb-48fb-b010-d363a936e746"
  - "QA-d028e302-8262-428c-9030-98d46b4b0cd3"
generated:
  by: "claude-code/claude-opus-5-6"
  at: "2026-12-29T18:25:09+09:00"
---
# CI パイプライン（flake check の os×system マトリクスと E2E ジョブ）

## 範囲

GitHub Actions 上の `test.yml` のうち、**flake check と E2E の系統**と、テストを実行しないが
同じ workflow が抱える対応表生成（`test-doc-matrix`）。あわせて、全 workflow が参照する外部 action の
固定（`actions.lock` と、それを検証する `verify-lockfile.yml`）を持つ。同居する `sara` ジョブだけは
[トレーサビリティ検証基盤（sara によるドキュメントグラフの機械検証）](traceability-verification.md) の担当で、本 item には入らない。

## 構成

テスト層の分離（lib = nix-unit / namaka、engine = Go ユニット + tmpdir 統合、E2E = 非 NixOS 環境）
に対応して、**`nix flake check` に集約した層**と **E2E** を別ジョブに置く。

| ジョブ | 内容 | 実行環境 |
|---|---|---|
| `changes` | 変更検出。後続ジョブの実行条件を outputs で返す | `ubuntu-latest` |
| `flake-check` | `nix flake check -L`（lib のテスト・engine の Go check・`dev/tests/` の契約テストを集約） | os×system の 3 環境マトリクス |
| `go-coverage` | `nix build` の checkPhase が出す coverprofile を Job Summary へ表示する。計測のみで、閾値による不合格判定を持たない（他 PR とのマージ順依存を避けるため） | `ubuntu-latest` |
| `e2e` | CI 用 devShell から E2E ハーネスを実行し、フィクスチャへ `layat apply` して FS / nix profile / rollback をアサートする | `ubuntu-latest` |
| `test-doc-matrix` | `dev/scripts/test-doc-matrix.sh` でテスト資産 ⇔ CASE ⇔ TC ⇔ RISK の対応表を生成し、Job Summary へ出力 + artifact へアップロードする | `ubuntu-latest` |

最後の `test-doc-matrix` だけはテストを実行するジョブではなく、テスト資産とテスト文書
（→ Issue #304）の対応を読み物として出す生成ジョブ。生成物はリポジトリへコミットせず artifact
に留める — 生成元と併走する生成物はずれるうえ、その diff を読んでも対応の崩れは別途契約テスト
（`dev/tests/test-doc-map.sh`。担当は [トレーサビリティ検証基盤（sara によるドキュメントグラフの機械検証）](traceability-verification.md)）が機械で強制している以上のことは分からない。
Job Summary への出力はそのついでの表示手段で、サイズ上限に触れる場合は artifact への誘導へ
退避する。

マトリクスは `ubuntu-latest`=x86_64-linux / `ubuntu-24.04-arm`=aarch64-linux /
`macos-latest`=aarch64-darwin の 3 環境。x86_64-darwin は GitHub ホストの標準ランナーが
乏しいため CI 対象外で、`perSystem` の 4 system 定義は残したまま検証対象を 3 環境に絞る。

`checks.nix-unit` は sandbox の中で flake を評価し直す。flake の inputs が無く依存を
`--override-input` で渡せないため、この check だけネットワークを許可し、tack が pin を取得する。

Go の check（go-vet / golangci-lint）は `CGO_ENABLED=0` のピュア Go で実行する。layat は
cgo 未使用のため、サンドボックスに C コンパイラを持ち込まずに静的解析を実行できる。
golangci-lint は `flake.nix` の check が `--config` でリポジトリ直下の `.golangci.yml` を渡して実行する。

nix を使う `flake-check` / `go-coverage` / `e2e` / `test-doc-matrix` では、セットアップを
composite action `.github/actions/setup-nix`（`cachix/install-nix-action` +
`cachix/cachix-action`）に閉じる。`changes` は checkout と変更検出
action だけで完結し、nix を入れない。

`.github/workflows/` の全 workflow が参照する外部 action は、`setup-nix` の中もジョブの直書きも
**`gh actions-lock` が生成する `.github/workflows/actions.lock` で推移的な依存までコミット SHA に
固定する**。`uses:` には完全な semver タグ（`actions/checkout@v7.0.1` 等）を書き、同じリポジトリの
composite action は `uses: $/.github/actions/<name>` で参照する。版タグは同じ名前のまま中身を
差し替えられるが、runner はジョブの開始時に lockfile の SHA と照合するため、参照側を変えずに
実行される内容が変わることはない。更新は lockfile の差分として PR に現れ、マージ前の検証を必ず
通る。`verify-lockfile.yml` が pull_request と main への push で `gh actions-lock --verify` を
実行し、lockfile とワークフローの食い違いを検出する。これが本パイプラインの
引き受ける「不変な識別子での固定」の実体になる（→ [自動化が取り込む実行物は不変な識別子で固定し、権限は最小に絞り、不正入力では成果物を作る前に失敗する](../quality/automation-supply-chain-safety.md)）。

その先のコマンド実行は 2 通りに分かれる。`flake-check` と `go-coverage` は `nix flake check -L` /
`nix build` をそのまま実行し、`e2e` と `test-doc-matrix` は devShell 経由でスクリプトを実行する。
`e2e` は `nix develop .#ci -c tests/e2e/run.sh`。ハーネスは `layat` / `git` / `jq` /
`outturn-validate` など複数のツールと検証用の環境変数を必要とするため、それらを揃える CI 用
devShell を挟む。`test-doc-matrix` は `nix develop` の既定 devShell — 生成に go と jq /
yq-go と sara が同時に要り、`sara` ジョブが使う軽量な `sara` devShell では足りない。

## トリガと変更検出

`pull_request` + `workflow_dispatch` + `push: main`。テスト系のジョブを駆動するのは前 2 つで、
main への push を消費するのは対応表生成（`test-doc-matrix`）だけ。PR 経由運用（main へ直 push
しない）が前提であり、テスト系のジョブを main push で回しても PR チェックと重複するため。

対応表の生成は `--full` のインベントリ（モジュール全体の `go test -json` と nix-unit 各ファイルの
評価）を要して PR ごとに払うには重く、マージ後の状態から作れば足りるため、main push と
`workflow_dispatch` に負担させる。例外は生成の元と入力一式（スクリプトとそのデータファイル、
生成対象のテスト資産・テスト文書）を触る PR で、そのときはステップ段の filter に当たって当該
PR 上でも実行される。

そのため **`test-doc-matrix` 以外の全ジョブが `github.event_name != 'push'` のジョブ段ガードを
各自持つ**。変更検出（`changes`）は pull_request 以外のイベントを「実行する」と扱う設計なので、
ガードが無いと main push で `flake-check` / `go-coverage` / `e2e` / `sara` が新たに実行される。
`changes` 自身も同じガードを持つ。消費者が全て抜ける以上、検出だけ実行してもランナーを取る
意味がないため。トリガ段で `push` の対象ジョブを絞る手段が GitHub Actions に無い以上、
除外はジョブ段で書くしかない。

`flake-check` もこのガードだけは例外にせずジョブ段へ置く。required context の生成が要求される
のは pull_request のときだけなので、push で 3 環境のランナーを確保して即終了させる無駄の方を
避ける。以降で述べる `changes` による条件がステップ段を採るのはあくまで pull_request 内の
話で、この push ガードとは別の判断になる。

docs のみの変更で 3 環境マトリクスを回すのは無駄だが、**トリガ段の `paths` フィルタは使わない**。
required status check（→ [マージの条件（main の ruleset と required status checks）](merge-gate.md)）は生成されない check を `Expected` のままブロックするため、
`paths` で workflow ごと弾くと docs-only PR がマージ不能になる。代わりに専用の変更検出 composite
action（`.github/actions/changes`）を `changes` ジョブが呼び、後続ジョブがその outputs を条件にする。
「docs-only で nix を実走させない」意図は保ったまま、実現手段だけを移してある。

この `changes` の outputs を消費する側では、条件を置く段が required かどうかで分かれる
（`test-doc-matrix` は `changes` を使わずジョブローカルの filter を持つので、この分岐の外）。

| ジョブ | 条件を置く段 | 理由 |
|---|---|---|
| `flake-check` | **ステップ段**（`Setup Nix` / `Run nix flake check` の `if:`） | ジョブ段の `if:` だと matrix が展開されず、ruleset が要求する Linux の 2 つの `flake-check (os, system)` の context が生成されない。`Expected` のまま永久にマージがブロックされる |
| `e2e` / `go-coverage` | ジョブ段の `if:` | skip → "Skipped" = 成功扱いになるので required check でも成立する |

## 依存関係

- ここで出る check 名が [マージの条件（main の ruleset と required status checks）](merge-gate.md) の required status check の実体になる（macOS の `flake-check` は必須にしない）
- [バイナリキャッシュ（main push 時の cachix 投入）](binary-cache.md) はこのパイプラインと同じ 3 環境マトリクスと `setup-nix` を
  使うが、投入自体は独立した workflow が main push で自らビルドして行う。本パイプラインの
  ビルド結果を受け渡す関係ではない
- [ドキュメントサイト（Astro Starlight + Cloudflare Pages・ビルド時リファレンス生成）](docs-site.md) のビルド検証は本パイプラインの check 群へ加わる

`docs/dev/definition-of-done.md` の DOD-01（E2E 成功）/ DOD-02（flake check 成功）は、
このパイプラインのジョブを直接指す。

## 棄却した案

E2E をコンテナで回す案（`pkgs.dockerTools` によるテストイメージ自作）は、`install-nix-action` の
再発明として棄却されている。

## 出典

[CI の nix は install-nix-action で入れ、setup-nix composite action にまとめる](../adr/ci-nix-via-install-nix-action-and-setup-nix.md)、[CI の外部 action は actions.lock で固定し、uses には semver タグを書く](../adr/ci-actions-pinned-by-actions-lock.md)、[開発環境と CI シェルを dev/flake-module.nix に置き、partition で分ける](../adr/dev-environment-in-flake-partition.md)、
[flake の依存を tack で固定し、flake の inputs を持たない](../adr/flake-dependencies-pinned-with-tack.md)、
[テストを sandbox 可否で flake check と E2E に分ける](../adr/test-strategy-layers.md)、[キャッシュは 3 system の matrix ビルドで投入する](../adr/ci-cache-via-matrix-build.md)、
[flake check を 3 環境の os×system matrix で回す](../adr/flake-check-os-system-matrix.md)、[テスト系の CI を pull_request と workflow_dispatch で起動する](../adr/ci-triggers-pull-request-and-dispatch.md)、
[変更検出で nix を回さない PR の必須の確認を skip で通す](../adr/change-detection-gates-ci-jobs.md)、[Go の静的解析を CGO_ENABLED=0 で行う](../adr/go-checks-without-cgo.md)。
