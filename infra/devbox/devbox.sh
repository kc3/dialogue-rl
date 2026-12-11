#!/usr/bin/env bash
# Manage the dev box: start | stop | status | shell | ssh-proxy
# Reads the instance ID from Terraform output. Needs the AWS CLI and the
# Session Manager plugin, and an active SSO login (aws sso login --profile portfolio).
set -euo pipefail

cd "$(dirname "$0")"
PROFILE="${AWS_PROFILE:-portfolio}"
REGION="${AWS_REGION:-us-east-1}"
aws_() { aws --profile "$PROFILE" --region "$REGION" "$@"; }
id() { terraform output -raw instance_id; }

case "${1:-}" in
  start)
    # GPU capacity in one AZ comes and goes: retry InsufficientInstanceCapacity
    # for up to ~10 minutes before giving up.
    for attempt in $(seq 1 20); do
      if err=$(aws_ ec2 start-instances --instance-ids "$(id)" 2>&1 >/dev/null); then
        break
      fi
      if [[ "$err" != *InsufficientInstanceCapacity* || $attempt -eq 20 ]]; then
        echo "$err" >&2
        exit 1
      fi
      echo "no g6 capacity in this AZ yet, retrying in 30 s ($attempt/20)" >&2
      sleep 30
    done
    aws_ ec2 wait instance-running --instance-ids "$(id)"
    echo "running: $(id)"
    ;;
  stop)
    aws_ ec2 stop-instances --instance-ids "$(id)" >/dev/null
    aws_ ec2 wait instance-stopped --instance-ids "$(id)"
    echo "stopped: $(id)"
    ;;
  status)
    aws_ ec2 describe-instances --instance-ids "$(id)" \
      --query 'Reservations[0].Instances[0].State.Name' --output text
    ;;
  shell)
    aws_ ssm start-session --target "$(id)"
    ;;
  ssh-proxy)
    # Used as an SSH ProxyCommand (see infra/README.md). Pushes your public key
    # for 60 s via EC2 Instance Connect, then tunnels SSH over SSM.
    host="$2"; port="${3:-22}"; key="${DEVBOX_SSH_KEY:-$HOME/.ssh/id_ed25519.pub}"
    aws_ ec2-instance-connect send-ssh-public-key --instance-id "$host" \
      --instance-os-user ubuntu --ssh-public-key "file://$key" >/dev/null
    exec aws --profile "$PROFILE" --region "$REGION" ssm start-session --target "$host" \
      --document-name AWS-StartSSHSession --parameters "portNumber=$port"
    ;;
  *)
    echo "usage: $0 {start|stop|status|shell|ssh-proxy <instance-id> [port]}" >&2
    exit 1
    ;;
esac
