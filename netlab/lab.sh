#!/bin/bash
# Builds a small internet inside one container:
#   host --- natA --- wan (broker, STUN, TURN) --- natB --- guest
# NAT types: cone (Linux default, port restricted), sym (new port per destination),
#            block (outbound UDP dropped).
# Usage: lab.sh "<name> natA=cone natB=cone delay=20 jitter=0 loss=0 reorder=0 turn=0 cmd=bench|<script> ..."
set -u
cp -r /project /work && cd /work
export HOME=/tmp/home; mkdir -p $HOME
WAN=203.0.113
ns(){ ip netns exec "$@"; }
build(){
  for n in wan nata natb hosta guestb; do ip netns add $n; ns $n ip link set lo up; done
  ns wan ip link add br0 type bridge; ns wan ip link set br0 up
  ns wan ip addr add $WAN.10/24 dev br0; ns wan ip addr add $WAN.11/24 dev br0
  # A server on the internet always has a default route. Without one, coturn drops sessions.
  ns wan ip link add void0 type dummy; ns wan ip link set void0 up; ns wan ip route add default dev void0
  link(){ ip link add $2 netns $1 type veth peer name $4 netns $3; ns $1 ip link set $2 up; ns $3 ip link set $4 up; }
  link nata w0 wan wa; link natb w0 wan wb
  ns wan ip link set wa master br0; ns wan ip link set wb master br0
  link nata l0 hosta e0; link natb l0 guestb e0
  ns nata ip addr add $WAN.21/24 dev w0; ns natb ip addr add $WAN.22/24 dev w0
  ns nata ip addr add 10.1.0.1/24 dev l0; ns natb ip addr add 10.2.0.1/24 dev l0
  ns hosta ip addr add 10.1.0.2/24 dev e0; ns guestb ip addr add 10.2.0.2/24 dev e0
  ns hosta ip route add default via 10.1.0.1; ns guestb ip route add default via 10.2.0.1
  for n in nata natb; do ns $n sysctl -qw net.ipv4.ip_forward=1; done
  printf 'listener 1883 0.0.0.0\nsocket_domain ipv4\nprotocol websockets\nallow_anonymous true\n' > /tmp/mosq.conf
  ns wan mosquitto -c /tmp/mosq.conf >/tmp/mosq.log 2>&1 &
  ns wan turnserver -n --log-file=stdout --simple-log --no-tls --no-dtls --no-cli -L $WAN.10 -L $WAN.11 -E $WAN.10 --lt-cred-mech -u lab:lab -r lab --allow-loopback-peers >/tmp/turn.log 2>&1 &
  # The 1.8.0 duel code asks for its STUN server on port 19302.
  ns wan turnserver -n --log-file=stdout --simple-log --no-tls --no-dtls --no-cli -S -p 19302 -L $WAN.10 >/tmp/stun.log 2>&1 &
  sleep 1
}
nat(){ # namespace type
  ns $1 iptables -t nat -F; ns $1 iptables -F FORWARD
  # Unsolicited packets never enter, as on a home router.
  ns $1 iptables -A FORWARD -i w0 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  ns $1 iptables -A FORWARD -i w0 -j DROP
  # Drop early packets before the router itself tracks them, or Linux moves the mapping.
  ns $1 iptables -F INPUT; ns $1 iptables -A INPUT -i w0 -p udp -j DROP
  case $2 in
    sym) ns $1 iptables -t nat -A POSTROUTING -o w0 -j MASQUERADE --random-fully;;
    block) ns $1 iptables -A FORWARD -i l0 -p udp -j DROP; ns $1 iptables -t nat -A POSTROUTING -o w0 -j MASQUERADE;;
    *) ns $1 iptables -t nat -A POSTROUTING -o w0 -j MASQUERADE;;
  esac
}
shape(){ # delay ms each way, jitter, loss %, reorder %. Applied to what each player sends.
  for n in hosta guestb; do
    ns $n tc qdisc del dev e0 root 2>/dev/null
    local r=""; [ "$4" != 0 ] && r="reorder ${4}% 25%"
    # shellcheck disable=SC2086
    ns $n tc qdisc add dev e0 root netem limit 20000 delay ${1}ms ${2}ms loss ${3}% $r
  done
}
run(){
  local name=$1; shift
  local natA=cone natB=cone delay=20 jitter=0 loss=0 reorder=0 turn=0 path=p2p hz=60 bytes=300 secs=20 guests=1 cut=0 script=p2p_bench_test.gd project=. extra="" wait=60 fps=500
  for kv in "$@"; do local "$kv"; done
  nat nata $natA; nat natb $natB; shape $delay $jitter $loss $reorder
  local code; code=$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n' | tr a-f A-F)
  local opts="--net-broker=ws://$WAN.10:1883/mqtt --net-stun=stun:$WAN.10:3478,stun:$WAN.11:3478"
  [ $turn = 1 ] && opts="$opts --net-turn=turn:$WAN.10:3478 --net-turn_user=lab --net-turn_password=lab"
  rm -f /tmp/nightshift_race*
  local common="code=$code path=$path hz=$hz bytes=$bytes secs=$secs guests=$guests wait=$wait ${extra//+/ }"
  ns nata iptables -Z; ns natb iptables -Z
  # shellcheck disable=SC2086
  ns hosta env HOME=/tmp/h godot --headless --path $project --max-fps $fps --script $script -- role=host $common $opts > /tmp/host.log 2>&1 & local h=$!
  sleep .5
  local g=()
  for i in $(seq $guests); do
    # shellcheck disable=SC2086
    ns guestb env HOME=/tmp/g$i godot --headless --path $project --max-fps $fps --script $script -- role=guest index=$i $common $opts > /tmp/guest$i.log 2>&1 & g+=($!)
  done
  if [ "$cut" != 0 ]; then # seconds:length, a total outage
    sleep ${cut%%:*}; ns hosta tc qdisc replace dev e0 root netem loss 100%; sleep ${cut##*:}; shape $delay $jitter $loss $reorder
  fi
  wait $h; local rh=$?; local rg=0; for p in "${g[@]}"; do wait $p || rg=$?; done
  echo "=== $name [natA=$natA natB=$natB delay=$delay jitter=$jitter loss=$loss reorder=$reorder turn=$turn path=$path hz=$hz bytes=$bytes guests=$guests cut=$cut] exit $rh/$rg"
  grep -hE "RESULT|PASS|FAIL|SCRIPT ERROR|Parse Error|crash" /tmp/host.log; for i in $(seq $guests); do grep -hE "RESULT|PASS|FAIL|SCRIPT ERROR|Parse Error|crash" /tmp/guest$i.log; done | head -${show:-14}
  [ -n "${verbose:-}" ] && tail -40 /tmp/host.log /tmp/guest1.log
}
build
for spec in "$@"; do run $spec; done
