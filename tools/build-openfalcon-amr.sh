#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds PiliPlus-OpenFalcon into dist/org.openpen.piliplus.amr for Flutter 3.47.5 Sidecar.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PILI_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROOT_DIR="$(cd "${PILI_DIR}/.." && pwd)"
OF_DIR="${ROOT_DIR}/openfalcon"

DL_DIR="${OF_DL_DIR:-${ROOT_DIR}/build/.dl}"
BASE_FLUTTER="${DL_DIR}/flutter-sdk-3.47.5/flutter"
PILI_FLUTTER="${DL_DIR}/flutter-sdk-3.47.5-pili/flutter"

if [[ ! -x "${BASE_FLUTTER}/bin/flutter" ]]; then
    echo "[build-piliplus-amr] ERROR: Missing Flutter 3.47.5 base SDK at ${BASE_FLUTTER}" >&2
    exit 1
fi

# Clone isolated patched copy of Flutter 3.47.5 SDK
if [[ ! -x "${PILI_FLUTTER}/bin/flutter" ]]; then
    echo "[build-piliplus-amr] Creating isolated patched Flutter 3.47.5 SDK copy..."
    rm -rf "${DL_DIR}/flutter-sdk-3.47.5-pili"
    mkdir -p "${DL_DIR}/flutter-sdk-3.47.5-pili"
    cp -a "${BASE_FLUTTER}" "${PILI_FLUTTER}"
fi

# Pre-create clean git state in PILI_FLUTTER if .git wasn't present (release tarballs strip .git)
if [[ ! -d "${PILI_FLUTTER}/.git" ]]; then
    echo "[build-piliplus-amr] Initializing local git baseline in ${PILI_FLUTTER}/packages/flutter for patches..."
    (
        cd "${PILI_FLUTTER}"
        git init -q
        git config user.name "builder"
        git config user.email "builder@local"
        git add packages/flutter
        git commit -q -m "baseline"
    )
fi

export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.dev}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_CACHE="${DL_DIR}/pub-cache-pili"

DART_AOT_BIN="${PILI_FLUTTER}/bin/cache/dart-sdk/bin/dartaotruntime"
DARTDEV_AOT="${PILI_FLUTTER}/bin/cache/dart-sdk/bin/snapshots/dartdev_aot.dart.snapshot"
DART_CERT_ARGS=()
if [[ -n "${SSL_CERT_FILE:-}" && -f "${SSL_CERT_FILE}" ]]; then
    DART_CERT_ARGS+=(--root-certs-file="${SSL_CERT_FILE}")
elif [[ -n "${CURL_CA_BUNDLE:-}" && -f "${CURL_CA_BUNDLE}" ]]; then
    DART_CERT_ARGS+=(--root-certs-file="${CURL_CA_BUNDLE}")
fi

echo "[build-piliplus-amr] Resolving PiliPlus pub packages..."
(
    cd "${PILI_DIR}"
    FLUTTER_ROOT="${PILI_FLUTTER}" "${DART_AOT_BIN}" "${DART_CERT_ARGS[@]}" "${DARTDEV_AOT}" pub get --no-precompile
)

echo "[build-piliplus-amr] Applying PiliPlus Linux framework, material_ui, and danmaku patches..."
python3 - "${PILI_DIR}" "${PILI_FLUTTER}" <<'PYEOF'
import json
import pathlib
import re
import subprocess
import sys
import urllib.parse

app = pathlib.Path(sys.argv[1]).resolve()
sdk = pathlib.Path(sys.argv[2]).resolve()

def apply_patch_idempotent(repo_dir: pathlib.Path, patch_path: pathlib.Path):
    data = patch_path.read_text(encoding="utf-8").replace("\r\n", "\n").encode("utf-8")
    rev = subprocess.run(["git", "apply", "--reverse", "--check", "-"], cwd=repo_dir, input=data, capture_output=True)
    if rev.returncode == 0:
        return
    subprocess.run(["git", "apply", "-"], cwd=repo_dir, input=data, check=True)
    print(f"  applied {patch_path.name}")

# 1. Apply 23 PiliPlus framework patches to isolated Flutter 3.47.5 SDK
script = (app / "lib/scripts/patch.ps1").read_text(encoding="utf-8")
variables = dict(re.findall(r'\$(\w+)\s*=\s*"(lib/scripts/[^"\n]+)"', script))
group = re.search(r'\$patches\s*=\s*@\((.*?)\)', script, re.S).group(1)
for variable in re.findall(r'\$(\w+)', group):
    apply_patch_idempotent(sdk, app / variables[variable])

# 2. Apply material_ui patches in PUB_CACHE
cfg_path = (app / ".dart_tool/package_config.json").resolve()
cfg = json.loads(cfg_path.read_bytes())

def pkg_root(name: str) -> pathlib.Path:
    entry = next(p for p in cfg["packages"] if p["name"] == name)
    uri = urllib.parse.urljoin(cfg_path.as_uri(), entry["rootUri"])
    return pathlib.Path(urllib.parse.unquote(urllib.parse.urlparse(uri).path))

mat_dir = pkg_root("material_ui")
if not (mat_dir / ".git").exists():
    subprocess.run(["git", "init", "-q"], cwd=mat_dir, check=True)
    subprocess.run(["git", "config", "user.name", "builder"], cwd=mat_dir, check=True)
    subprocess.run(["git", "config", "user.email", "builder@local"], cwd=mat_dir, check=True)
    subprocess.run(["git", "add", "."], cwd=mat_dir, check=True)
    subprocess.run(["git", "commit", "-q", "-m", "baseline"], cwd=mat_dir, check=True)

for name in [
    "modal_barrier_material", "navigation_drawer", "popup_menu", "fab",
    "text_field", "scaffold", "refresh_indicator", "tabs",
]:
    apply_patch_idempotent(mat_dir, app / f"lib/scripts/material/{name}.patch")

# 3. Apply Roboto fallback font patch to canvas_danmaku in PUB_CACHE
dm_dir = pkg_root("canvas_danmaku")
dm_file = dm_dir / "lib/danmaku_screen.dart"
dm_txt = dm_file.read_text(encoding="utf-8")
if "_penFont =" not in dm_txt:
    old1 = "class _DanmakuScreenState<T> extends State<DanmakuScreen<T>>\n    with SingleTickerProviderStateMixin {"
    new1 = old1 + "\n  static const _penFont = bool.fromEnvironment('PILIPLUS_PEN') ? 'Roboto' : null;\n  String? _trackFont = _penFont;\n"
    assert old1 in dm_txt, "canvas_danmaku class anchor changed"
    dm_txt = dm_txt.replace(old1, new1, 1)

    old2 = "    DmUtils.fontFamily = DefaultTextStyle.of(context).style.fontFamily;"
    new2 = """    final family = DefaultTextStyle.of(context).style.fontFamily ?? _penFont;
    if (_penFont != null && _trackFont != family) {
      _trackFont = family;
      _danmakuHeight = _textPainter.height;
      if (!_danmakuHeight.isFinite || _danmakuHeight <= 0) {
        _trackFont = _penFont;
        _danmakuHeight = _textPainter.height;
      }
      if (_viewHeight > 0) _calcTracks();
    }
    DmUtils.fontFamily = _penFont == null ? family : _trackFont;"""
    assert old2 in dm_txt, "canvas_danmaku didChangeDependencies anchor changed"
    dm_txt = dm_txt.replace(old2, new2, 1)

    old3 = "          style: TextStyle(\n            fontSize: _option.fontSize,"
    new3 = "          style: TextStyle(\n            fontFamily: _trackFont,\n            fontSize: _option.fontSize,"
    assert old3 in dm_txt, "canvas_danmaku TextPainter anchor changed"
    dm_txt = dm_txt.replace(old3, new3, 1)
    dm_file.write_text(dm_txt, encoding="utf-8")
    print("  applied canvas_danmaku font fallback")
PYEOF

OPENFALCON_SKIP_CNATIVEAPI=1 "${OF_DIR}/tools/build-flutter-amr.sh" \
    --flutter-root "${PILI_FLUTTER}" \
    --project "${PILI_DIR}" \
    --dart-define PILIPLUS_PEN=true \
    --dart-define OPENFALCON_PEN=true \
    "$@"
