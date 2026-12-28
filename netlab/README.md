# Network lab

One Linux container that builds a small internet from network namespaces: a host and guests behind separate routers, a WebSocket MQTT server, STUN and TURN. Use it to test connection setup and gameplay under delay, loss and different router types. It is a simulation. It cannot show that two real homes will connect.

```sh
./p2p/Fetch.ps1                               # once, for the Linux library
godot --headless --import                     # once per project
docker build -t nightshift-netlab netlab
docker run --rm --privileged -v "$PWD:/project:ro" nightshift-netlab \
  "clean delay=25 jitter=2 script=p2p_race_test.gd fps=60" \
  "strict natA=sym natB=sym turn=1 delay=25 script=p2p_race_test.gd fps=60" \
  "dogfight delay=30 jitter=8 loss=2 project=air script=tests/p2p_flight.gd fps=60"
```

`--privileged` is needed for network namespaces. The project is mounted read-only and copied inside.

| Option | Values |
|---|---|
| natA, natB | `cone` (one public port), `sym` (new port per destination), `block` (no outbound UDP) |
| delay, jitter, loss, reorder | ms, ms, %, %. Applied to what each side sends |
| cut | `start:length` in seconds, a total outage |
| turn | `1` offers the TURN server |
| guests, secs, fps | guest processes, race length, frame cap |
| path | `p2p`, or the 1.8.0 path: `mqtt` for Racing, `legacy` for Air |
| extra | more script arguments, joined by `+`, such as `cap=10` for the public broker's message cap |

Scripts: `p2p_bench_test.gd` (transport only), `p2p_race_test.gd`, `tests/p2p_flight.gd`, `p2p_check_test.gd`.
