#!/bin/sh
# Clears out-of-sync markers DRBD leaves behind when a node returns and resyncs
# from two peers: the paused resync is ended without clearing its bitmap, and
# nothing revisits it. Drop once DRBD ships LINBIT/drbd e8f97cc8 (not in 9.3.5).
#
# Repairs only that bug, proven from the source's kernel log. Anything else is
# left alone, and DrbdOutOfSyncStuck notifies.
# No braces around variables: Flux would substitute them.
set -eu
ns=piraeus-datastore
work=$(mktemp -d)

on() { # node, command...
  pod=$(awk -v n="$1" '$1 == n { print $2 }' "$work/pods"); shift
  kubectl -n $ns exec "$pod" -c linstor-satellite -- "$@"
}

# Every satellite's DRBD status, as {node: [resources]}.
snapshot() {
  kubectl -n $ns get pods -l app.kubernetes.io/component=linstor-satellite \
    -o jsonpath='{range .items[*]}{.spec.nodeName}{" "}{.metadata.name}{"\n"}{end}' > "$work/pods"
  : > "$work/parts"
  while read -r node _; do
    on "$node" drbdsetup status --json < /dev/null > "$work/one" ||
      { echo "$node: satellite not reachable, trying again next run"; exit 0; }
    jq -c --arg n "$node" '{($n): .}' "$work/one" >> "$work/parts"
  done < "$work/pods"
  jq -s add "$work/parts" > "$work/status"
}

# Markers between exactly one pair of replicas, with everything else healthy:
# "resource volume source target target-node-id KiB". Only a Secondary is a target.
candidates() {
  jq -r '
    [to_entries[] | .key as $node | .value[] | {node: $node, res: .name, r: .}] | group_by(.res)[]
    | . as $all
    | [$all[] | select(any(.r.devices[]; ."disk-state" != "Diskless"))] as $disks
    | [$disks[] | .node as $s | .r.connections[] | .name as $t | ."peer-node-id" as $id | ."peer-role" as $role
       | .peer_devices[] | select(."out-of-sync" > 0)
       | {s: $s, t: $t, id: $id, role: $role, vol: .volume, kib: ."out-of-sync"}] as $m
    | select($m | length > 0)
    | select(($disks | length) >= 3)
    | select(all($disks[].r.devices[]; ."disk-state" == "UpToDate" and .quorum))
    | select(all($all[].r.connections[]; ."connection-state" == "Connected"))
    | select(all($all[].r.connections[].peer_devices[];
        ."replication-state" == "Established" and ."resync-suspended" == "no"))
    | select([$m[] | [.s, .t] | sort] | unique | length == 1)
    | $m[] | select(.role == "Secondary")
    | "\($all[0].res) \(.vol) \(.s) \(.t) \(.id) \(.kib)"' "$work/status"
}

# The source must have logged this bug as the last resync event for the pair,
# for at least the blocks still marked (an online verify that found differences
# would come later). The target must have left as Secondary, and no Primary may
# have been lost: after a Primary crash the replicas can really differ.
is_bug() { # resource volume source target KiB
  on "$3" dmesg < /dev/null | grep -F "drbd $1" > "$work/log" || return 1
  last=$(grep -E "^\[[^]]*\] drbd $1/$2 drbd[0-9]+ $4: " "$work/log" |
    grep -iE 'Began resync|verify|expected n_oos:' | tail -n 1)
  bits=$(echo "$last" | sed -n 's/.*expected n_oos:\([0-9]*\) to be 0.*/\1/p')
  [ -n "$bits" ] && [ $(($5 / 4)) -le "$bits" ] || return 1
  ! grep -qF 'peer( Primary -> Unknown )' "$work/log" || return 1
  grep -F "drbd $1 $4: " "$work/log" | grep -qF 'peer( Secondary -> Unknown )'
}

snapshot
candidates > "$work/first"
[ -s "$work/first" ] || { echo "nothing to repair"; exit 0; }
# Still there a minute later, or it was a resync finishing.
sleep "$SETTLE_SECONDS"
snapshot
candidates > "$work/second"

while read -r res vol src dst id kib; do
  grep -q "^$res $vol $src $dst $id " "$work/first" || continue
  if ! is_bug "$res" "$vol" "$src" "$dst" "$kib"; then
    echo "$res/$vol: $kib KiB marked $src -> $dst, not provably the known bug, leaving it"
    continue
  fi
  echo "$res/$vol: re-sending $kib KiB from $src to $dst"
  on "$src" drbdsetup invalidate-remote "$res" "$id" "$vol" --reset-bitmap=no < /dev/null
  for _ in $(seq 60); do
    sleep 5
    left=$(on "$src" drbdsetup status "$res" --json < /dev/null | jq --arg t "$dst" --argjson v "$vol" '
      [.[].connections[] | select(.name == $t).peer_devices[] | select(.volume == $v)
       | select(."out-of-sync" > 0 or ."peer-disk-state" != "UpToDate")] | length')
    [ "$left" != 0 ] || { echo "$res/$vol: in sync"; exit 0; }
  done
  echo "$res/$vol: still not in sync after 5 minutes"
  exit 1
done < "$work/second"
