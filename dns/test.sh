#!/usr/bin/env bash
# Start the DNS hierarchy, check it, then stop a server and check again.
set -euo pipefail
cd "$(dirname "$0")"
trap 'docker compose down -v >/dev/null 2>&1' EXIT

ask() { docker compose exec -T resolver dig +time=2 +tries=2 "$@"; }
check() { # check <label> <text to find> <output>
    if grep -qE -- "$2" <<<"$3"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "$3"; exit 1; fi
}

docker compose up -d --build --quiet-pull >/dev/null 2>&1
for _ in $(seq 20); do
    [ -n "$(ask @172.30.0.13 web.demo.lab +short 2>/dev/null || true)" ] && break
    sleep 1
done

check "root sends 'lab' queries to the TLD server"   "ns\.lab\."       "$(ask @172.30.0.10 web.demo.lab +norecurse)"
check "TLD sends 'demo.lab' queries to ns1 and ns2"  "ns2\.demo\.lab\." "$(ask @172.30.0.11 web.demo.lab +norecurse)"
check "secondary copied the zone and answers for it" "flags:.* aa"     "$(ask @172.30.0.13 web.demo.lab +norecurse)"
check "resolver walks the tree to the answer"        "172\.30\.0\.50"  "$(ask @172.30.0.14 web.demo.lab +short)"
sleep 2
check "repeat query comes from cache (TTL dropped)"  "IN[[:space:]]+A" "$(ask @172.30.0.14 web.demo.lab +noall +answer | awk '$2 < 60')"

docker compose stop primary >/dev/null 2>&1
docker compose exec -T resolver rndc flush >/dev/null 2>&1 || docker compose restart resolver >/dev/null 2>&1
sleep 2
check "primary stopped: name still resolves"         "172\.30\.0\.50"  "$(ask @172.30.0.14 web.demo.lab +short)"
