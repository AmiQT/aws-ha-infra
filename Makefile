.PHONY: init fmt validate plan apply destroy smoke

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
