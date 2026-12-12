#!/bin/bash
# Setup on top of the Deep Learning Base AMI (driver + CUDA already installed).
# Rendered by Terraform's templatefile(). Runs on first boot; safe to run again.
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get -o DPkg::Lock::Timeout=300 update
apt-get -o DPkg::Lock::Timeout=300 install -y --no-install-recommends \
  cmake ninja-build git build-essential ec2-instance-connect

# Tracing tools. linux-tools-aws keeps perf in step with kernel upgrades.
apt-get -o DPkg::Lock::Timeout=300 install -y --no-install-recommends \
  "linux-tools-$(uname -r)" linux-tools-aws bpftrace bpfcc-tools
# Let perf run without sudo.
echo 'kernel.perf_event_paranoid = 1' >/etc/sysctl.d/99-perf.conf
sysctl -p /etc/sysctl.d/99-perf.conf

# uv for the ubuntu user
sudo -u ubuntu bash -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'

# Stop the box when it's idle (see idle_stop.sh)
echo '${idle_stop_b64}' | base64 -d >/usr/local/bin/devbox-idle-stop
chmod 755 /usr/local/bin/devbox-idle-stop

cat >/etc/systemd/system/devbox-idle-stop.service <<'UNIT'
[Unit]
Description=Stop the dev box when it is idle

[Service]
Type=oneshot
Environment=IDLE_MINUTES=${gpu_idle_stop_minutes}
ExecStart=/usr/local/bin/devbox-idle-stop
UNIT

cat >/etc/systemd/system/devbox-idle-stop.timer <<'UNIT'
[Unit]
Description=Check once a minute whether the dev box is idle

[Timer]
OnBootSec=1min
OnUnitActiveSec=1min
AccuracySec=5s

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now devbox-idle-stop.timer
