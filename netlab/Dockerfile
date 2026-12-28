# syntax=docker/dockerfile:1.10
# Test lab only. Never part of a game build. See netlab/README.md.
FROM debian:trixie-slim
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    iproute2 iptables coturn mosquitto libfontconfig1 procps ca-certificates unzip tcpdump && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:c7316e1fd782ad276a4d985a7673b5976eaaa8d90561a2bea5289210dc53e9ba https://github.com/godotengine/godot-builds/releases/download/4.5-stable/Godot_v4.5-stable_linux.x86_64.zip /tmp/godot.zip
RUN unzip -q /tmp/godot.zip -d /opt && mv /opt/Godot_v4.5-stable_linux.x86_64 /usr/local/bin/godot && chmod +x /usr/local/bin/godot && rm /tmp/godot.zip
COPY lab.sh /lab.sh
ENTRYPOINT ["bash","/lab.sh"]
