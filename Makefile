# Tests and dev box shortcuts. Dev box setup: infra/README.md.

.PHONY: test test-engine dev-up dev-down dev-status dev-ssh dev-shell

# ---- tests ----------------------------------------------------------------

BUILD_DIR ?= build
BUILD_TYPE ?= Release
# Ninja if installed, otherwise CMake's default generator (Make).
CMAKE_GENERATOR := $(if $(shell command -v ninja),-G Ninja,)

test:         ## Python tests
	uv run pytest

test-engine:  ## Configure, build and run the C++/CUDA engine tests (GPU tests skip without a GPU)
	@test -f $(BUILD_DIR)/CMakeCache.txt || \
	  cmake -S engine -B $(BUILD_DIR) $(CMAKE_GENERATOR) -DCMAKE_BUILD_TYPE=$(BUILD_TYPE)
	cmake --build $(BUILD_DIR) -j
	ctest --test-dir $(BUILD_DIR) --output-on-failure

# ---- dev box --------------------------------------------------------------

DEVBOX := infra/devbox/devbox.sh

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
