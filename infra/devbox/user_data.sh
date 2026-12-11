#!/bin/bash
# First-boot setup on top of the Deep Learning Base AMI (driver + CUDA already installed).
set -euxo pipefail

apt-get update
apt-get install -y --no-install-recommends cmake ninja-build git build-essential ec2-instance-connect

# uv for the ubuntu user
sudo -u ubuntu bash -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'
