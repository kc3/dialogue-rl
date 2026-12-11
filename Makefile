# Dev box shortcuts. See infra/README.md for setup.
DEVBOX := infra/devbox/devbox.sh

.PHONY: dev-up dev-down dev-status dev-ssh dev-shell

dev-up:      ## Start the GPU dev box and wait until it's running
	@$(DEVBOX) start

dev-down:    ## Stop the dev box (the disk is kept)
	@$(DEVBOX) stop

dev-status:  ## Show the dev box state
	@$(DEVBOX) status

SSH_KEY ?= $(HOME)/.ssh/id_ed25519

dev-ssh:     ## SSH into the dev box over SSM (needs the Session Manager plugin)
	@ssh -i $(SSH_KEY) -o StrictHostKeyChecking=accept-new \
	  -o ProxyCommand="$(CURDIR)/$(DEVBOX) ssh-proxy %h %p" \
	  ubuntu@$$(terraform -chdir=infra/devbox output -raw instance_id)

dev-shell:   ## Shell over SSM, no SSH config needed
	@$(DEVBOX) shell
