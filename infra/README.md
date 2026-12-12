# infra

Terraform for the project's AWS resources. Everything uses the `portfolio` SSO profile in `us-east-1`.

- `bootstrap/`: the S3 bucket for Terraform state. Applied once, with local state.
- `devbox/`: the GPU dev box (g6.xlarge, 1x NVIDIA L4), reached through SSM Session Manager with no open ports.
- `budget/`: cost budgets with email alerts, filtered on `project = dialogue-rl`.

## Prerequisites

- Terraform ≥ 1.10, AWS CLI v2
- [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) for the AWS CLI
- An active login: `aws sso login --profile portfolio`

## First-time setup

```bash
# 1. State bucket
cd infra/bootstrap
terraform init && terraform apply
terraform output state_bucket

# 2. Dev box
cd ../devbox
cp backend.hcl.example backend.hcl      # fill in the bucket name from step 1
terraform init -backend-config=backend.hcl
terraform apply
```

The first boot runs `user_data.sh` on top of the AWS Deep Learning Base AMI, which already has the NVIDIA driver and CUDA. It installs cmake, ninja, git, uv, the tracing tools (`perf`, `bpftrace`, `bpfcc-tools`) and the idle check. It takes a few minutes after the instance shows as running. Later edits to `user_data.sh` or `idle_stop.sh` don't reach an existing box: run them there by hand.

## Daily use

From the repository root:

```bash
make dev-up       # start; retries for up to ~10 min if the AZ is out of g6 capacity
make dev-ssh      # SSH over SSM (key: SSH_KEY, default ~/.ssh/id_ed25519)
make dev-down     # stop and wait until stopped; the disk is kept
make dev-status
make dev-shell    # SSM shell, no SSH
```

Or call the script directly:

```bash
infra/devbox/devbox.sh start     # start and wait until running
infra/devbox/devbox.sh shell     # shell over SSM
infra/devbox/devbox.sh stop      # stop; the disk is kept
infra/devbox/devbox.sh status
```

### SSH and VS Code Remote-SSH

Add to `~/.ssh/config`, with the instance ID from `terraform output instance_id`:

```
Host devbox
  HostName i-xxxxxxxxxxxxxxxxx
  User ubuntu
  IdentityFile ~/.ssh/id_ed25519
  ProxyCommand /path/to/dialogue-rl/infra/devbox/devbox.sh ssh-proxy %h %p
```

Then `ssh devbox`, or connect to `devbox` from VS Code Remote-SSH. Each connection pushes your public key for 60 seconds through EC2 Instance Connect, so no key is stored on the box.

## Cost

Every resource is tagged `project = dialogue-rl` (lowercase; tag keys are case-sensitive). `project` is active as a cost allocation tag, so Cost Explorer can filter or group by it. New configs should set it in the provider's `default_tags`.

- Running: the g6.xlarge on-demand rate (roughly $0.80/hour in us-east-1; check current pricing).
- Stopped: only the 200 GB gp3 volume (about $16/month).

### Idle stop

Two independent checks stop a forgotten box:

- **On the box** (`idle_stop.sh`, every minute): stops after 45 minutes with the GPU at 0%, no SSM session (shell or SSH) and a CPU load below 0.5. Log: `journalctl -u devbox-idle-stop`. To pause it until the next boot: `sudo systemctl stop devbox-idle-stop.timer`.
- **CloudWatch alarm:** stops after 30 minutes below 5% average CPU, **even with a session open**. Change it with `idle_stop_minutes` and `idle_cpu_percent`; `idle_stop_minutes = 0` disables it.

### Budgets

| Budget | Limit | Period | Email alerts |
|---|---|---|---|
| `dialogue-rl-total` | $500 | 2026-12-10 to 2027-06-30 | 50%, 80%, 100% actual |
| `dialogue-rl-monthly` | $200 | monthly | 80% actual, 100% forecast |

```bash
cd infra/budget
cp backend.hcl.example backend.hcl                  # fill in the bucket name
cp terraform.tfvars.example terraform.tfvars        # fill in the alert addresses (git-ignored)
terraform init -backend-config=backend.hcl
terraform apply
```

Budgets only send email; they don't stop anything. AWS cost data lags usage by hours, so alerts do too. AWS deletes the total budget after its end date: extend `project_end` if the project runs longer.

`terraform destroy` in `devbox/` deletes the instance and its disk. Push your work first.
