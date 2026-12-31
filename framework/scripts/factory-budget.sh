#!/usr/bin/env bash
# Read trusted factory-side journal. Costs are external measurements, never model assertions.
set -eu
die() { printf 'factory-budget: %s\n' "$*" >&2; exit 2; }
[ "$#" -ge 2 ] || die 'usage: factory-budget.sh check <journal> <sessions> <seconds> <cost-micros> | report <journal>'
action=$1; journal=$2; shift 2
[ -f "$journal" ] || journal=/dev/null
case "$action" in
  check)
    [ "$#" -eq 3 ] || die 'check requires three limits (0 = unlimited)'
    for n in "$@"; do case "$n" in 0|[1-9]*) ;; *) die 'limits must be non-negative integers' ;; esac
      case "$n" in *[!0-9]*) die 'limits must be non-negative integers' ;; esac
    done
    awk -F '\t' -v s="$1" -v t="$2" -v c="$3" '
      NF>=6 {n++; sec+=$5; if($8 ~ /^[0-9]+$/) cost+=$8; else unknown=1}
      END {
        if(s && n>=s) {print "session budget reached"; exit 4}
        if(t && sec>=t) {print "agent time budget reached"; exit 4}
        if(c && (unknown || cost>=c)) {print "cost budget reached or prior cost unknown"; exit 4}
      }' "$journal"
    ;;
  report)
    [ "$#" -eq 0 ] || die 'report takes one journal'
    printf 'role\tmodel\tsessions\tagent_seconds\tnonzero_exits\tcost_micros\n'
    awk -F '\t' 'NF>=6 {
      k=$3 "\t" ($7==""?"unknown":$7); n[k]++; sec[k]+=$5; bad[k]+=($4!=0)
      if($8 ~ /^[0-9]+$/) cost[k]+=$8; else unknown[k]=1
    }
    END {for(k in n) printf "%s\t%d\t%d\t%d\t%s\n",k,n[k],sec[k],bad[k],unknown[k]?"unknown":sprintf("%.0f",cost[k])}' "$journal" |
      LC_ALL=C sort
    ;;
  *) die 'unknown action' ;;
esac
