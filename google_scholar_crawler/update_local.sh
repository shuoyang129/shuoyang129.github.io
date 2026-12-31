#!/usr/bin/env bash
# Fetch Google Scholar citation data on this machine and publish it to
# origin/google-scholar-stats. GitHub Actions shared IPs are often blocked
# (HTTP 403); running locally avoids that.
#
# Usage (from the repository root or any directory):
#   bash google_scholar_crawler/update_local.sh
#
# Optional environment:
#   GOOGLE_SCHOLAR_ID   Scholar user id (default: value in _config.yml, else JJEEfUIAAAAJ)
#   HTTP_PROXY / HTTPS_PROXY / http_proxy / https_proxy
#                       Honored by the crawler if already set in your shell.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CRAWLER_DIR="${SCRIPT_DIR}"
RESULTS_DIR="${CRAWLER_DIR}/results"
DEFAULT_SCHOLAR_ID="JJEEfUIAAAAJ"
STATS_BRANCH="google-scholar-stats"
DATA_FILE="gs_data.json"
BADGE_FILE="gs_data_shieldsio.json"

info() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

resolve_scholar_id() {
  if [[ -n "${GOOGLE_SCHOLAR_ID:-}" ]]; then
    printf '%s' "${GOOGLE_SCHOLAR_ID}"
    return
  fi

  local config="${REPO_ROOT}/_config.yml"
  if [[ -f "${config}" ]]; then
    local parsed
    parsed="$(
      python3 - "${config}" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"scholar\.google\.com/citations\?user=([A-Za-z0-9_-]+)", text)
print(match.group(1) if match else "")
PY
    )"
    if [[ -n "${parsed}" ]]; then
      printf '%s' "${parsed}"
      return
    fi
  fi

  printf '%s' "${DEFAULT_SCHOLAR_ID}"
}

ensure_python_deps() {
  if python3 -c "import scholarly, jsonpickle, httpx" >/dev/null 2>&1; then
    return
  fi

  info "Installing crawler dependencies into ${CRAWLER_DIR}/.venv ..."
  python3 -m venv "${CRAWLER_DIR}/.venv"
  # shellcheck disable=SC1091
  source "${CRAWLER_DIR}/.venv/bin/activate"
  pip install -q -r "${CRAWLER_DIR}/requirements.txt"
}

validate_results() {
  python3 - "${RESULTS_DIR}/${DATA_FILE}" "${RESULTS_DIR}/${BADGE_FILE}" <<'PY'
import json, sys

data_path, badge_path = sys.argv[1], sys.argv[2]
try:
    with open(data_path, encoding="utf-8") as fh:
        data = json.load(fh)
    with open(badge_path, encoding="utf-8") as fh:
        badge = json.load(fh)
except FileNotFoundError as exc:
    sys.exit(f"Missing result file: {exc.filename}")
except json.JSONDecodeError as exc:
    sys.exit(f"Invalid JSON: {exc}")

if not isinstance(data, dict) or not data:
    sys.exit("gs_data.json is empty or not an object")

cited = data.get("citedby")
pubs = data.get("publications")
if not isinstance(cited, int) or cited <= 0:
    sys.exit(f"Invalid citedby: {cited!r}")
if not isinstance(pubs, dict) or len(pubs) < 5:
    sys.exit(f"Publications missing or incomplete: {pubs!r}")
if not isinstance(badge, dict) or badge.get("message") != str(cited):
    sys.exit(f"Badge count {badge.get('message')!r} != citedby {cited}")

print(f"{cited}\t{len(pubs)}")
PY
}

cleanup_worktree() {
  if [[ -n "${WORKTREE_DIR:-}" && -d "${WORKTREE_DIR}" ]]; then
    git -C "${REPO_ROOT}" worktree remove --force "${WORKTREE_DIR}" >/dev/null 2>&1 || rm -rf "${WORKTREE_DIR}"
  fi
  git -C "${REPO_ROOT}" worktree prune >/dev/null 2>&1 || true
}

need_cmd git
need_cmd python3

cd "${REPO_ROOT}"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "Not a git repository: ${REPO_ROOT}"
git remote get-url origin >/dev/null 2>&1 || fail "Git remote 'origin' is not configured."

SCHOLAR_ID="$(resolve_scholar_id)"
export GOOGLE_SCHOLAR_ID="${SCHOLAR_ID}"

info "Google Scholar local sync"
info "  Scholar ID : ${GOOGLE_SCHOLAR_ID}"
if [[ -n "${HTTPS_PROXY:-${https_proxy:-${HTTP_PROXY:-${http_proxy:-}}}}" ]]; then
  info "  Proxy      : using HTTP(S)_PROXY from the current shell"
else
  info "  Proxy      : none (direct connection)"
fi

ensure_python_deps
if [[ -x "${CRAWLER_DIR}/.venv/bin/python" ]]; then
  PYTHON="${CRAWLER_DIR}/.venv/bin/python"
else
  PYTHON="python3"
fi

# Drop stale outputs so a failed crawl cannot republish yesterday's files.
rm -f "${RESULTS_DIR}/${DATA_FILE}" "${RESULTS_DIR}/${BADGE_FILE}" \
      "${RESULTS_DIR}/${DATA_FILE}.tmp" "${RESULTS_DIR}/${BADGE_FILE}.tmp"

info "Fetching citation data with google_scholar_crawler/main.py ..."
if ! (cd "${CRAWLER_DIR}" && "${PYTHON}" main.py); then
  fail "Crawler failed. Working tree and ${STATS_BRANCH} were left unchanged."
fi

[[ -f "${RESULTS_DIR}/${DATA_FILE}" && -f "${RESULTS_DIR}/${BADGE_FILE}" ]] \
  || fail "Crawler finished without writing result JSON. Nothing was pushed."

if ! VALIDATION="$(validate_results)"; then
  fail "Result JSON failed validation. Nothing was pushed."
fi
CITEDBY="${VALIDATION%%$'\t'*}"
PUB_COUNT="${VALIDATION##*$'\t'}"
info "Fetched ${CITEDBY} total citations across ${PUB_COUNT} publications."

WORKTREE_DIR=""
trap cleanup_worktree EXIT

info "Updating origin/${STATS_BRANCH} in an isolated worktree ..."
git fetch origin "${STATS_BRANCH}"

WORKTREE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/scholar-stats-XXXXXX")"
rmdir "${WORKTREE_DIR}"
# Detach so this never checks out or dirties the caller's current branch.
git worktree add --detach "${WORKTREE_DIR}" "origin/${STATS_BRANCH}" >/dev/null

cp "${RESULTS_DIR}/${DATA_FILE}" "${WORKTREE_DIR}/${DATA_FILE}"
cp "${RESULTS_DIR}/${BADGE_FILE}" "${WORKTREE_DIR}/${BADGE_FILE}"

git -C "${WORKTREE_DIR}" add "${DATA_FILE}" "${BADGE_FILE}"
if git -C "${WORKTREE_DIR}" diff --cached --quiet; then
  info "Citation files on ${STATS_BRANCH} are already up to date. Nothing to push."
  exit 0
fi

if ! git -C "${WORKTREE_DIR}" config user.name >/dev/null || ! git -C "${WORKTREE_DIR}" config user.email >/dev/null; then
  fail "Git user.name / user.email are not set. Configure them, then re-run."
fi

git -C "${WORKTREE_DIR}" commit -m "Update Google Scholar citation data (${CITEDBY} citations)" >/dev/null
git -C "${WORKTREE_DIR}" push origin "HEAD:${STATS_BRANCH}"

info "Pushed ${DATA_FILE} and ${BADGE_FILE} to origin/${STATS_BRANCH}."
info "Done. Your current branch and working tree were not modified."
