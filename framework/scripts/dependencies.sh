#!/usr/bin/env bash
# Master DAG, optional sixth data column: comma-separated numeric IDs, or empty/dash.
set -eu
[ "$#" -eq 2 ] && [ "$1" = ready ] || { echo 'usage: dependencies.sh ready <master>' >&2; exit 2; }
awk -F'|' '
function trim(s) {gsub(/^[ \t]+|[ \t]+$/, "", s); return s}
function error(s) {print "dependencies: " s > "/dev/stderr"; bad=1}
$2 ~ /^[ \t]*[0-9]+[ \t]*$/ {
  id=trim($2); p=trim($3); gsub(/`/, "", p)
  if (id in status) error("duplicate ID " id)
  if (p in paths) error("duplicate path " p)
  if (p !~ /^(specs|openspec)\/[A-Za-z0-9_\/.-]+\.md$/ || p ~ /(^|\/)\.\.(\/|$)/) error("invalid path " p)
  segments=split(p,parts,"/"); slice=parts[segments]
  if(slice=="frame.md") slice=parts[segments-1]; else sub(/\.md$/,"",slice)
  if(slice !~ /^[A-Za-z0-9_-]+$/ || slices[slice]++) error("duplicate or invalid slice state ID " slice)
  paths[p]=1; order[++n]=id; path[id]=p; status[id]=trim($5)
  deps[id]=trim($7)
}
END {
  for (i=1;i<=n;i++) {
    id=order[i]; d=deps[id]
    if (d=="" || d=="—" || d=="-") continue
    size=split(d, items, ",")
    for(j=1;j<=size;j++) {
      dep=trim(items[j])
      if (!(dep in status)) {error("unknown dependency " dep " for " id); continue}
      if ((id SUBSEP dep) in edge) {error("duplicate dependency " dep " for " id); continue}
      edge[id,dep]=1; degree[id]++
      if(status[dep]!="done") blocked[id]=1
    }
  }
  # Kahn traversal detects cycles even in completed rows.
  for (k=1;k<=n;k++) {
    found=0
    for(i=1;i<=n;i++) {
      id=order[i]
      if (!seen[id] && !degree[id]) {
        seen[id]=1; found=1
        for(j=1;j<=n;j++) if ((order[j] SUBSEP id) in edge) degree[order[j]]--
      }
    }
    if (!found) break
  }
  for(i=1;i<=n;i++) if (!seen[order[i]]) error("cycle involving " order[i])
  if(bad) exit 2
  for(i=1;i<=n;i++) {id=order[i]; if(status[id]!="done" && !blocked[id]) print path[id]}
}' "$2"
