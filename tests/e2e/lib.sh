# shellcheck shell=bash
# E2E ハーネス共通ライブラリ。各シナリオが source し、隔離した一時 HOME / XDG_STATE_HOME 下で
# 実 nix を使って `layat` を駆動し、FS / profile / 世代の結果をアサートする。

# 多重 source を防ぐ。
if [ -n "${_LAYAT_E2E_LIB:-}" ]; then return 0; fi
_LAYAT_E2E_LIB=1

# lib.sh の位置からリポジトリルートを解決する（cwd に依存しない）。
_E2E_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$_E2E_LIB_DIR/../.." && pwd)"
export REPO_ROOT

# layat バイナリ。CI では ci devShell が PATH に載せる。LAYAT で上書き可能。
LAYAT="${LAYAT:-layat}"
export LAYAT

# 実行環境の nix system 名（fixture flake の system 次元・HM activationPackage の選択に使う）。
E2E_SYSTEM="$(nix eval --impure --raw --expr 'builtins.currentSystem')"
export E2E_SYSTEM

# 全 fixture flake が共有する systems リスト（4 system・root flake と揃える）。
E2E_SYSTEMS='[ "x86_64-linux" "aarch64-linux" "aarch64-darwin" "x86_64-darwin" ]'

# ---- ログ / アサーション -----------------------------------------------------

_E2E_FAILS=0

e2e_log()  { printf '    %s\n' "$*"; }
e2e_step() { printf '\n>>> %s\n' "$*"; }

e2e_pass() { printf '    \033[32mok\033[0m   %s\n' "$*"; }
e2e_fail() {
	printf '    \033[31mFAIL\033[0m %s\n' "$*" >&2
	_E2E_FAILS=$((_E2E_FAILS + 1))
}

# シナリオ末尾で呼ぶ。1 件でも失敗していれば非ゼロ終了。
e2e_finish() {
	if [ "$_E2E_FAILS" -ne 0 ]; then
		printf '\n%d 件のアサーションが失敗しました\n' "$_E2E_FAILS" >&2
		exit 1
	fi
}

assert_symlink() {
	# $1: パス, $2(任意): 期待するリンク先
	if [ ! -L "$1" ]; then
		e2e_fail "symlink であるべき: $1"
		return
	fi
	if [ "$#" -ge 2 ]; then
		local got; got="$(readlink "$1")"
		if [ "$got" != "$2" ]; then
			e2e_fail "symlink 先が不一致: $1 -> $got (期待: $2)"
			return
		fi
	fi
	e2e_pass "symlink: $1"
}

assert_real_dir() {
	# 通常ディレクトリ（symlink ではない）であること。
	if [ -d "$1" ] && [ ! -L "$1" ]; then
		e2e_pass "通常ディレクトリ: $1"
	else
		e2e_fail "通常ディレクトリであるべき（symlink 不可）: $1"
	fi
}

assert_exists() {
	if [ -e "$1" ]; then e2e_pass "存在: $1"; else e2e_fail "存在すべき: $1"; fi
}

assert_absent() {
	# symlink が壊れていても検知できるよう -e ではなく -e || -L で判定。
	if [ ! -e "$1" ] && [ ! -L "$1" ]; then
		e2e_pass "不在: $1"
	else
		e2e_fail "不在であるべき: $1"
	fi
}

assert_file_eq() {
	# $1: パス, $2: 期待する内容（行）
	local got; got="$(cat "$1" 2>/dev/null || true)"
	if [ "$got" = "$2" ]; then
		e2e_pass "内容一致: $1"
	else
		e2e_fail "内容不一致: $1 = '$got' (期待: '$2')"
	fi
}

assert_writable() {
	if [ -w "$1" ]; then e2e_pass "書込可: $1"; else e2e_fail "書込可であるべき: $1"; fi
}

# ---- outturn エンベロープ検証（--json） -------------------------

# layat を --json 付きで実行してエンベロープを保存し、終了コードの一致と outturn-validate の適合と、
# workingDirectory が絶対パスであることを確認する。
run_json() { # $1: 期待 exit code, $2: エンベロープ保存先, $3...: layat 引数
	local want="$1" out="$2"
	shift 2
	local code=0
	layat "$@" --json >"$out" || code=$?
	if [ "$code" -eq "$want" ]; then
		e2e_pass "exit $code: layat $* --json"
	else
		e2e_fail "exit $code (期待 $want): layat $* --json"
	fi
	local findings
	if findings="$(outturn-validate "$out" 2>&1)"; then
		e2e_pass "outturn 適合: $(basename "$out")"
	else
		e2e_fail "outturn 適合違反: $(basename "$out"): $findings"
	fi
	assert_json "$out" "workingDirectory が絶対パス: $(basename "$out")" \
		'.workingDirectory | type == "string" and startswith("/")'
}

# エンベロープへの jq アサート。式が true を返すことを確認する。
assert_json() { # $1: エンベロープ, $2: 説明, $3: jq 式
	local got
	got="$(jq -r "$3" "$1" 2>&1)"
	if [ "$got" = "true" ]; then
		e2e_pass "$2"
	else
		e2e_fail "$2 (jq: $3 → $got)"
	fi
}

# ---- 環境の隔離 --------------------------------------------------------------

# 隔離した一時 HOME / XDG_STATE_HOME を作り export する。EXIT trap で消す。
# profile（nix-env --set）は XDG_STATE_HOME 配下に作られるため、ランナーの実 state を汚さない。
e2e_isolate() {
	E2E_WORK="$(mktemp -d)"
	export HOME="$E2E_WORK/home"
	export XDG_STATE_HOME="$E2E_WORK/state"
	mkdir -p "$HOME" "$XDG_STATE_HOME"
	# prune が走査する system 基底（絶対パス）を隔離先へ向ける。dir は作らない（基底の不在は正常系）。
	export LAYAT_SYSTEM_PROFILE_BASE="$E2E_WORK/system"
	# system mode の記録基底（<その値>/layat/...）も隔離先へ向ける。
	export LAYAT_SYSTEM_STATE_DIR="$E2E_WORK/sysstate"
	# ユーザー設定 $XDG_CONFIG_HOME/layat/config.toml も隔離先へ向ける。
	export XDG_CONFIG_HOME="$E2E_WORK/config"
	# 一時 HOME には nix の設定が無いため、ランナーの実設定（experimental-features 等）を引き継ぐ。
	export NIX_CONFIG="${NIX_CONFIG:-}
experimental-features = nix-command flakes"
	# shellcheck disable=SC2064
	trap "rm -rf '$E2E_WORK'" EXIT
	e2e_log "work=$E2E_WORK home=$HOME state=$XDG_STATE_HOME"
}

# .tack/pins.lock.json が固定した pin を flake input の URL（rev と narHash 付き）で出力する。
e2e_pin_url() { # $1: pin 名
	jq -r --arg name "$1" '.[$name]
		| "github:\(.owner)/\(.repo)/\(.rev)?narHash=\(.narHash | @uri)"' "$REPO_ROOT/.tack/pins.lock.json"
}

# fixture flake の inputs 定義を出力する（layat を REPO_ROOT の path: input で参照し、
# 他の input は layat の tack の pin と同じ rev に固定する）。
# 引数: $1 = 追加 input（任意・with-hm / with-flake-parts）
e2e_flake_inputs() {
	printf '  inputs.layat.url = "path:%s";\n' "$REPO_ROOT"
	printf '  inputs.nixpkgs.url = "%s";\n' "$(e2e_pin_url nixpkgs)"
	case "${1:-}" in
	with-hm)
		printf '  inputs.home-manager.url = "%s";\n' "$(e2e_pin_url home-manager)"
		printf '  inputs.home-manager.inputs.nixpkgs.follows = "nixpkgs";\n'
		;;
	with-flake-parts)
		printf '  inputs.flake-parts.url = "%s";\n' "$(e2e_pin_url flake-parts)"
		printf '  inputs.flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";\n'
		;;
	esac
}

# layat を実行する（dirty git tree 警告など stderr ノイズは通すが、結果はアサーションで判定）。
# E2E_AS_ROOT=1 の間は e2e_root_init が解決した root ランナー越しに実行する。
layat() {
	if [ "${E2E_AS_ROOT:-0}" = 1 ]; then
		e2e_as_root "$LAYAT" "$@"
	else
		command "$LAYAT" "$@"
	fi
}

# euid 0 で実行するランナーを解決する。user namespace（unshare -Ur）を優先し、使えなければ
# sudo -n。どちらも使えなければ失敗する（skip しない）。
# E2E_ROOT_MODE は userns（root の成果物が実 uid の所有）か real（実 root の所有）。
e2e_root_init() {
	if unshare -Ur true 2>/dev/null; then
		_E2E_ROOT_RUNNER=(unshare -Ur)
		E2E_ROOT_MODE=userns
	elif sudo -n true 2>/dev/null; then
		# 隔離した環境は sudo の環境引き継ぎに頼らず env の引数で root 側へ渡す
		# （sudo のポリシーが --preserve-env を無視しても隔離先が保たれる）。
		_E2E_ROOT_RUNNER=(sudo -n -- env
			"PATH=$PATH" "HOME=$HOME" "XDG_STATE_HOME=$XDG_STATE_HOME" "XDG_CONFIG_HOME=$XDG_CONFIG_HOME"
			"LAYAT_SYSTEM_PROFILE_BASE=$LAYAT_SYSTEM_PROFILE_BASE" "LAYAT_SYSTEM_STATE_DIR=$LAYAT_SYSTEM_STATE_DIR"
			"NIX_CONFIG=$NIX_CONFIG")
		E2E_ROOT_MODE=real
		# root 所有のファイルが残るため、後始末も root で行う。
		# shellcheck disable=SC2064
		trap "sudo -n rm -rf '$E2E_WORK'" EXIT
	else
		e2e_fail "root を取得できない（unshare -Ur も sudo -n も不可）"
		exit 1
	fi
	e2e_log "root runner: ${_E2E_ROOT_RUNNER[*]} (mode=$E2E_ROOT_MODE)"
}

# e2e_root_init が解決した root ランナー越しに任意のコマンドを実行する。
e2e_as_root() { "${_E2E_ROOT_RUNNER[@]}" "$@"; }

# legacy（shell.nix / default.nix）シナリオ用: tack がピン留めした nixpkgs の store path を
# NIX_PATH にエクスポートする。使い捨ての probe flake で他 fixture と同じ pin を解決する。
e2e_pin_nix_path() {
	local probe="$E2E_WORK/nixpkgs-probe"
	mkdir -p "$probe"
	cat >"$probe/flake.nix" <<EOF
{
$(e2e_flake_inputs)
  outputs = { self, nixpkgs, layat }: { nixpkgsPath = nixpkgs.outPath; };
}
EOF
	local path
	path="$(nix eval --raw "$probe#nixpkgsPath")"
	export NIX_PATH="nixpkgs=$path"
}
