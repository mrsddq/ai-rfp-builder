.PHONY: help tf-init tf-workspace tf-plan tf-apply tf-validate tf-fmt deploy deploy-dev deploy-dev1 deploy-base-infra-dev1-p1 deploy-base-infra-dev1-p1-apply deploy-base-infra-dev1-p2 deploy-base-infra-dev1-p2-apply deploy-service deploy-core deploy-models validate destroy lint test

ENV ?= dev
PROJECT ?= foundation
REGION ?= ap-south-1
SERVICE ?= rfpb-platform-apps
# Credential resolution. Three modes, because this repo now spans two accounts
# and a CI runner, and each one authenticates differently:
#
#   1. SSO, wrapped      -- foundation/platform/data/services/audit for ENV=dev1,
#                           the hubble-dev account (000000000000). hubble-dev is an
#                           SSO profile; aws2-wrap turns its SSO cache into real
#                           credentials. Unchanged from before.
#   2. Plain IAM profile -- ENV=dev, the NEGD account (000000000000): network and
#                           base-infra (unchanged), plus cicd/platform/data/services/
#                           audit (RFPB-89, Jenkins-driven deployment). negd-iam is
#                           an IAM *user*, not SSO. aws2-wrap must never be pointed
#                           at a non-SSO profile: it reads an SSO cache the profile
#                           does not have.
#   3. Bare (CI)         -- Jenkins runs terraform in a pod whose credentials are
#                           injected by the EKS Pod Identity association on
#                           JenkinsExecutionRole. They are already in the process
#                           environment, so there is no profile to name and nothing
#                           to wrap. Naming one would point the SDK at a
#                           ~/.aws/config the container does not have and break the
#                           ambient chain. Set CI=1 (or CI=true) to get bare
#                           `terraform`. Not covered by the plan for this ticket;
#                           added because JenkinsExecutionRole exists and this is
#                           the only mode it can use.
#
# env AWS_PROFILE= rather than a --profile flag because `terraform init` gets its
# credentials from the environment; a .tfbackend file cannot carry a profile.
AWS_PROFILE_DEFAULT ?= hubble-dev
SSO_PROFILES ?= hubble-dev
AWS_PROFILE_base-infra_dev := negd-iam
AWS_PROFILE_network_dev := negd-iam
AWS_PROFILE_cicd_dev := negd-iam
AWS_PROFILE_platform_dev := negd-iam
AWS_PROFILE_data_dev := negd-iam
AWS_PROFILE_foundation_dev := negd-iam
AWS_PROFILE_services_dev := negd-iam
AWS_PROFILE_audit_dev := negd-iam
AWS_PROFILE_rfpb-platform-apps_dev := negd-iam
AWS_PROFILE_shared-certs_nonprod := negd-iam
AWS_PROFILE := $(if $(AWS_PROFILE_$(PROJECT)_$(ENV)),$(AWS_PROFILE_$(PROJECT)_$(ENV)),$(AWS_PROFILE_DEFAULT))
# CI=false and CI=0 mean "not CI", not "CI mode with a falsey name".
TF_CI := $(filter-out false 0,$(strip $(CI)))
TF_CRED = $(if $(TF_CI),,$(if $(filter $(AWS_PROFILE),$(SSO_PROFILES)),aws2-wrap --profile $(AWS_PROFILE),env AWS_PROFILE=$(AWS_PROFILE)))

# AWS_PROFILE is an input to the resolution above and must never leak into a child
# process on its own. Make re-exports any variable that came from the environment,
# so without this an operator with AWS_PROFILE already exported would have this
# file's value exported over it -- silently breaking mode 3, where the whole point
# is that no profile is named. Modes 1 and 2 pass the profile explicitly, by flag
# or by `env`, so nothing needs the exported copy.
unexport AWS_PROFILE

# Extra flags appended to tf-plan ONLY, e.g. TF_ARGS='-target=module.iam_roles'.
# -target belongs on tf-plan: tf-apply consumes a saved plan file, which already
# encodes the targets, and Terraform rejects -target alongside one. Passing
# TF_ARGS to tf-apply is accepted by make and ignored by the recipe.
TF_ARGS ?=

PARALLELISM ?= 30
TF_PROJECT_DIR := terraform/projects/$(PROJECT)
TF_PLAN_FILE := $(ENV).tfplan

# Opt-in: resolve the operator's current public address and add it to the EKS
# API allow-list for this run. := inside the ifeq means the curl runs only when
# asked, and only once. Note that "only when asked" means only when ALLOW_MY_IP=1
# is set -- but when it IS set, this block is evaluated at PARSE time for EVERY
# target, `make help` and `make lint` included, and the $(error) below aborts them
# too. Correct, and surprising enough to say out loud.
# Note the resolved address does land in Terraform state.
# Forgetting ALLOW_MY_IP=1 on a later run makes the plan want to REMOVE the
# address; a stable office or VPN CIDR in vars/<env>.tfvars is the durable fix.
ALLOW_MY_IP ?= 0
IP_VAR :=
ifeq ($(ALLOW_MY_IP),1)
  MY_IP := $(shell curl -s --max-time 5 https://checkip.amazonaws.com | tr -d '\n')
  ifeq ($(strip $(MY_IP)),)
    $(error ALLOW_MY_IP=1 but the public IP lookup returned nothing; re-run without it or pass the CIDR via TF_ARGS)
  endif
  IP_VAR := -var='extra_public_access_cidrs=["$(MY_IP)/32"]'
endif

help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# -reconfigure is what makes switching ENV in an already-initialised project
# directory actually re-read ./backends/$(ENV).tfbackend instead of silently
# reusing the backend cached in .terraform/ -- without it, `make tf-plan ENV=dev1`
# after a dev run kept dev's bucket AND dev's account, surfacing as a
# cross-account AssumeRole AccessDenied.
#
# The rm guard exists because -reconfigure then hits a second trap: init aborts
# if the workspace named in .terraform/environment (the workspace selected by the
# PREVIOUS ENV) does not exist under the NEW backend -- interactively it asks you
# to pick one from the new backend's list, non-interactively it dies with
# "Failed to select workspace: EOF". It re-triggers on every ENV flip, not just
# the first, so it cannot be answered away. Dropping the stale marker selects
# `default` for the duration of init only; tf-workspace immediately selects (or
# creates) $(ENV) right after, and no state is read in between.
#
# -input=false then guarantees any remaining prompt (e.g. an incomplete
# -backend-config) fails fast with a readable error instead of hanging or
# EOF-ing. Jenkins already sets TF_INPUT=false, but the guarantee belongs here so
# it holds for every non-interactive caller, not just that one pipeline.
tf-init: ## Initialize Terraform for PROJECT and ENV (e.g., make tf-init PROJECT=foundation ENV=dev)
	@cd $(TF_PROJECT_DIR) && if [ -f .terraform/environment ] && [ "$$(cat .terraform/environment)" != "$(ENV)" ]; then \
	  echo "tf-init: dropping stale workspace selection '$$(cat .terraform/environment)' before re-initialising for ENV=$(ENV)"; \
	  rm -f .terraform/environment; \
	fi
	cd $(TF_PROJECT_DIR) && $(TF_CRED) terraform init -backend-config=./backends/$(ENV).tfbackend -reconfigure -input=false

tf-workspace: tf-init ## Select or create workspace for ENV
	cd $(TF_PROJECT_DIR) && $(TF_CRED) terraform workspace select $(ENV) || $(TF_CRED) terraform workspace new $(ENV)

tf-plan: tf-workspace ## Plan Terraform changes for PROJECT and ENV; -target goes here only, tf-apply ignores it
	cd $(TF_PROJECT_DIR) && $(TF_CRED) terraform plan -parallelism=$(PARALLELISM) -var-file=./vars/base.tfvars -var-file=./vars/$(ENV).tfvars $(IP_VAR) $(TF_ARGS) -out=$(TF_PLAN_FILE)

tf-apply: tf-workspace ## Apply the saved plan for PROJECT and ENV (non-interactive; run tf-plan first)
	cd $(TF_PROJECT_DIR) && $(TF_CRED) terraform apply -parallelism=$(PARALLELISM) $(TF_PLAN_FILE)

tf-validate: ## Validate Terraform configuration for PROJECT (offline, no backend)
	cd $(TF_PROJECT_DIR) && terraform init -backend=false && terraform validate

tf-fmt: ## Format all Terraform files
	terraform fmt -recursive terraform/

# tf-apply-stack: ## Apply all projects in dependency order (foundation → platform → data → services)
#	@echo "TODO: Orchestration wrapper to iterate projects in dependency order"
#	@echo "foundation → platform → data → services (with per-release granularity in services)"

deploy: ## Deploy RFPB Platform Apps to dev (default: make deploy-dev for explicit env)
	make deploy-dev

deploy-dev: ## Deploy RFPB Platform Apps to dev (NEGD account)
	@echo "Deploying RFPB Platform Apps to dev (NEGD)..."
	make tf-init PROJECT=services ENV=dev
	make tf-plan PROJECT=services ENV=dev
	make tf-apply PROJECT=services ENV=dev

deploy-dev1: ## Deploy RFPB Platform Apps to dev1 (hubble-dev account)
	@echo "Deploying RFPB Platform Apps to dev1 (hubble-dev)..."
	make tf-init PROJECT=services ENV=dev1
	make tf-plan PROJECT=services ENV=dev1
	make tf-apply PROJECT=services ENV=dev1

deploy-base-infra-dev1-p1: ## Deploy base-infra dev1 Phase 1 (bootstrap, negd-iam user)
	@echo "base-infra dev1 Phase 1: Bootstrap with negd-iam credentials..."
	@cd terraform/projects/base-infra && \
	  if [ -f .terraform/environment ] && [ "$$(cat .terraform/environment)" != "dev1" ]; then \
	    echo "  Removing stale workspace selection"; \
	    rm -f .terraform/environment; \
	  fi
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra init -backend-config=./backends/dev1.tfbackend -reconfigure -input=false
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra workspace select dev1 || env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra workspace new dev1
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra validate
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra fmt -check
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra plan -parallelism=$(PARALLELISM) -var-file=./vars/base.tfvars -var-file=./vars/dev1.tfvars -out=dev1.tfplan
	@echo "✓ Phase 1 plan ready at terraform/projects/base-infra/dev1.tfplan"
	@echo "  Review changes and run: make deploy-base-infra-dev1-p1-apply"

deploy-base-infra-dev1-p1-apply: ## Apply base-infra dev1 Phase 1 plan
	@echo "Applying base-infra dev1 Phase 1..."
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra apply -parallelism=$(PARALLELISM) dev1.tfplan
	@echo "✓ Phase 1 apply complete. Next: Verify cluster health and then proceed to Phase 2"

deploy-base-infra-dev1-p2: ## Deploy base-infra dev1 Phase 2 (assume TerraformExecutionRole after phase 1)
	@echo "base-infra dev1 Phase 2: Migrate to TerraformExecutionRole..."
	@echo "  Ensure assume_role is uncommented in backends/dev1.tfbackend first"
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra init -backend-config=./backends/dev1.tfbackend -reconfigure -migrate-state -input=false
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra validate
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra plan -parallelism=$(PARALLELISM) -var-file=./vars/base.tfvars -var-file=./vars/dev1.tfvars -out=dev1.tfplan
	@echo "✓ Phase 2 plan ready (expect 0 changes)"
	@echo "  Run: make deploy-base-infra-dev1-p2-apply"

deploy-base-infra-dev1-p2-apply: ## Apply base-infra dev1 Phase 2 plan
	@echo "Applying base-infra dev1 Phase 2..."
	env AWS_PROFILE=negd-iam terraform -C terraform/projects/base-infra apply -parallelism=$(PARALLELISM) dev1.tfplan
	@echo "✓ Phase 2 complete. Run 'make validate ENV=dev1' to confirm cluster health"

deploy-service: ## Deploy specific RFPB service (api/extraction/retrieval/web/ingestion) to ENV (e.g., make deploy-service SERVICE=api ENV=dev)
	@if [ -z "$(SERVICE)" ] || [ "$(SERVICE)" = "rfpb-platform-apps" ]; then \
		echo "Deploying full RFPB Platform Apps to $(ENV)..."; \
		make tf-init PROJECT=services ENV=$(ENV); \
		make tf-plan PROJECT=services ENV=$(ENV) TF_ARGS='-target=helm_release.rfpb_platform_apps'; \
		make tf-apply PROJECT=services ENV=$(ENV); \
	else \
		echo "ERROR: deploy-service only supports full platform deployment via SERVICE=rfpb-platform-apps"; \
		exit 1; \
	fi

deploy-core: ## Deploy core Helm charts for ENV
	cd helm && helmfile -e $(ENV) --selector layer=infrastructure apply
	cd helm && helmfile -e $(ENV) --selector layer=networking apply
	cd helm && helmfile -e $(ENV) --selector layer=data apply
	cd helm && helmfile -e $(ENV) --selector layer=observability apply

deploy-models: ## Deploy ML models for ENV
	bash scripts/deploy/deploy-models.sh $(ENV)

validate: ## Run health checks against ENV
	python python/scripts/health_check.py --env $(ENV) --format table

destroy: ## Destroy infrastructure for ENV (dangerous!)
	@echo "WARNING: This will destroy all $(ENV) infrastructure!"
	@read -p "Type '$(ENV)' to confirm: " confirm && [ "$$confirm" = "$(ENV)" ]
	cd $(TF_DIR) && terraform destroy

lint: ## Run linters
	cd python && ruff check .
	cd terraform && terraform fmt -check -recursive

test: ## Run Python tests
	cd python && pytest tests/ -v --cov=mlops --cov-report=term-missing

backup: ## Trigger Velero backup for ENV
	bash scripts/backup/velero-backup.sh --action full --env $(ENV)

security-scan: ## Run security scans
	bash scripts/security/rotate-secrets.sh --check-only --env $(ENV)
	trivy fs --severity HIGH,CRITICAL .
