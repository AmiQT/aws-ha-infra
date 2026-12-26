.PHONY: init fmt validate plan apply destroy smoke emu-up emu-plan emu-apply emu-destroy emu-down

init:
	terraform init

fmt:
	terraform fmt -recursive

validate:
	terraform fmt -check -recursive
	terraform validate

plan:
	terraform plan -out=tfplan

apply:
	terraform apply tfplan

destroy:
	terraform destroy

# Hit the ALB a few times — you should see different instance IDs / AZs.
smoke:
	@URL=$$(terraform output -raw app_url); \
	for i in 1 2 3 4 5 6; do curl -s $$URL/; echo; done

# ---------------------------------------------------------------------------
# Zero-cost local playground via Official AWS Emulator (Linux / WSL2 + Docker)
# ---------------------------------------------------------------------------
EMU_PORT ?= 9297
EMU_RANGE ?= 9298-9317
EMU_TF_DIR ?= $(HOME)/.cache/tf-aws-ha-emulator
EMU_ENV = unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE; \
	export AWS_ENDPOINT_URL=https://127.0.0.1:$(EMU_PORT) \
	AWS_SHARED_CREDENTIALS_FILE=$(HOME)/.aws/emulator/$(EMU_PORT)/emulator_credentials \
	AWS_CONFIG_FILE=$(HOME)/.aws/emulator/$(EMU_PORT)/config \
	AWS_CA_BUNDLE=$(HOME)/.aws/emulator/$(EMU_PORT)/ca.pem \
	SSL_CERT_FILE=$(HOME)/.aws/emulator/$(EMU_PORT)/ca.pem \
	AWS_EC2_METADATA_DISABLED=true \
	AWS_DISABLE_HOST_PREFIX_INJECTION=true \
	AWS_REGION=us-west-2 \
	AWS_DEFAULT_REGION=us-west-2 \
	TF_DATA_DIR=$(EMU_TF_DIR)

emu-up:
	@mkdir -p $(HOME)/.aws/emulator-docker $(HOME)/.aws/emulator $(EMU_TF_DIR)
	@if ! docker image inspect aws-emulator >/dev/null 2>&1; then \
		printf '%s\n' \
			'FROM public.ecr.aws/amazonlinux/amazonlinux:2023-minimal' \
			'RUN curl -fsSL "https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/latest/aws-emulator-$$(uname -m).rpm" -o /tmp/aws-emulator.rpm && rpm -i /tmp/aws-emulator.rpm && rm /tmp/aws-emulator.rpm && mkdir -p /home/emulator && chown 1000 /home/emulator' \
			'USER 1000' \
			'ENV HOME=/home/emulator EMULATOR_BIND_ADDRESS=0.0.0.0' \
			'ENTRYPOINT ["aws-emulator"]' > $(HOME)/.aws/emulator-docker/Dockerfile; \
		docker build -t aws-emulator $(HOME)/.aws/emulator-docker; \
	fi
	@if ! docker ps --format '{{.Names}}' | grep -qx aws-emulator; then \
		docker rm -f aws-emulator >/dev/null 2>&1 || true; \
		docker run -d --name aws-emulator --restart unless-stopped \
			--memory=2g --memory-swap=2g \
			--user "$$(id -u):$$(id -g)" \
			-p 127.0.0.1:$(EMU_PORT):$(EMU_PORT) \
			-p 127.0.0.1:$(EMU_RANGE):$(EMU_RANGE) \
			-e EMULATOR_LISTENER_PORT_RANGE=$(EMU_RANGE) \
			-e HOME="$(HOME)" \
			-v "$(HOME)/.aws/emulator:$(HOME)/.aws/emulator" \
			aws-emulator -p $(EMU_PORT) --telemetry off; \
	fi
	@for i in $$(seq 30); do \
		if [ -f "$(HOME)/.aws/emulator/$(EMU_PORT)/ca.pem" ] && curl -sf --cacert "$(HOME)/.aws/emulator/$(EMU_PORT)/ca.pem" https://127.0.0.1:$(EMU_PORT)/__admin/health >/dev/null; then \
			echo "AWS Emulator ready on https://127.0.0.1:$(EMU_PORT)"; \
			break; \
		fi; \
		sleep 1; \
	done
	@curl -sf --cacert "$(HOME)/.aws/emulator/$(EMU_PORT)/ca.pem" https://127.0.0.1:$(EMU_PORT)/__admin/health >/dev/null
	@if [ ! -d "$(EMU_TF_DIR)/providers" ]; then TF_DATA_DIR=$(EMU_TF_DIR) terraform init -backend=false -input=false; fi

emu-plan: emu-up
	@$(EMU_ENV); terraform plan -state="$(EMU_TF_DIR)/emulator.tfstate" -var="region=us-west-2"

emu-apply: emu-up
	@$(EMU_ENV); terraform apply -auto-approve -state="$(EMU_TF_DIR)/emulator.tfstate" -var="region=us-west-2"

emu-destroy: emu-up
	@$(EMU_ENV); terraform destroy -auto-approve -state="$(EMU_TF_DIR)/emulator.tfstate" -var="region=us-west-2"

emu-down:
	@docker rm -f aws-emulator >/dev/null 2>&1 || true
	@rm -f "$(EMU_TF_DIR)/emulator.tfstate" "$(EMU_TF_DIR)/emulator.tfstate.backup"
	@echo "AWS Emulator stopped and local playground state cleared."
