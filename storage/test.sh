#!/usr/bin/env bash
# Build a two-node replicated volume, then stop a node and read the data back.
set -euo pipefail
cd "$(dirname "$0")"
trap 'docker compose down -v >/dev/null 2>&1' EXIT

on() { docker compose exec -T "$@"; }
check() { if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1 (got '$2')"; exit 1; fi; }

docker compose up -d --build >/dev/null 2>&1
sleep 5
on node1 gluster peer probe node2 >/dev/null
sleep 3
on node1 sh -c 'gluster --mode=script volume create mirror replica 2 node1:/bricks/m node2:/bricks/m force && gluster volume start mirror' >/dev/null
on node1 sh -c 'gluster --mode=script volume create spread node1:/bricks/s node2:/bricks/s force && gluster volume start spread' >/dev/null
sleep 3
on client sh -c 'mkdir -p /mnt/mirror /mnt/spread; mount -t glusterfs node1:/mirror /mnt/mirror; mount -t glusterfs node1:/spread /mnt/spread; for i in $(seq 20); do echo $i > /mnt/spread/f$i; done; echo hello > /mnt/mirror/file'

check "replicated: node1 holds the file" "$(on node1 cat /bricks/m/file)" hello
check "replicated: node2 holds the file" "$(on node2 cat /bricks/m/file)" hello
a=$(on node1 sh -c 'find /bricks/s -maxdepth 1 -name "f*" -size +0 | wc -l'); b=$(on node2 sh -c 'find /bricks/s -maxdepth 1 -name "f*" -size +0 | wc -l')
check "distributed: 20 files split as $a + $b" "$((a + b)) $((a > 0 && b > 0))" "20 1"
docker compose kill node2 >/dev/null 2>&1
check "node2 stopped: client still reads the file" "$(on client timeout 90 cat /mnt/mirror/file)" hello
