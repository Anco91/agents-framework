#!/usr/bin/env bash
# Seal the approved design and backlog intent. This is a process gate, not a signature.
set -eu
design=specs/PROJECT_DESIGN.md
backlog=specs/BACKLOG.md
seal=specs/DESIGN_APPROVAL
die() { echo "design-gate: $*" >&2; exit 2; }
hash() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | awk '{print $1}'
  else shasum -a 256 | awk '{print $1}'; fi
}
baseline() {
  [ -f "$design" ] && [ -f "$backlog" ] || die "missing $design or $backlog"
  [ ! -L "$design" ] && [ ! -L "$backlog" ] || die 'symlinks are not allowed'
  if grep -q '^TODO:' "$design"; then die 'resolve design TODOs before approval'; fi
  for section in 'Product and scope' 'Journeys and interactions' 'Domain and data' 'Architecture and contracts' 'Quality and regression' 'Security and operations' 'Delivery policy'; do
    awk -v heading="## $section" '$0 == heading {active=1; next} /^## / {active=0} active && /[^[:space:]]/ {found=1} END {exit !found}' "$design" ||
      die "missing or empty section: $section"
  done
  printf 'design %s\n' "$(hash <"$design")"
  printf 'backlog %s\n' "$(sed 's/^- \[[xX]\] /- [ ] /' "$backlog" | hash)"
}
case "${1:-}" in
  approve)
    [ "${2:-}" = --confirm ] && [ "$#" -eq 2 ] || die 'approve --confirm is required'
    [ "${AGENTS_FW_ORCHESTRATED:-}" != 1 ] || die 'agents cannot approve design'
    [ ! -L "$seal" ] || die 'approval cannot be a symlink'
    value=$(baseline) || exit 2
    printf '%s\n' "$value" >"$seal"
    echo 'Design sealed; commit the design, backlog and approval before running the factory.'
    ;;
  check)
    if [ ! -e "$seal" ] && [ ! -L "$seal" ] && [ "${AGENTS_FW_LEGACY_UNAPPROVED:-}" = 1 ]; then
      echo 'design-gate: legacy migration opt-out' >&2
      exit 0
    fi
    [ -f "$seal" ] && [ ! -L "$seal" ] || die 'no approval; run approve --confirm after discovery'
    value=$(baseline) || exit 2
    [ "$value" = "$(cat "$seal")" ] || die 'approved design or backlog intent changed'
    ;;
  *) die 'usage: design-gate.sh approve --confirm | check' ;;
esac
