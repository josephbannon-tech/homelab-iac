.PHONY: init fmt validate plan plan-out apply apply-plan destroy smoke-plan smoke-apply secrets-edit secrets-check

# Secrets live encrypted in secrets.sops.tfvars.json (SOPS + age, see README).
# `sops exec-file` decrypts to a private temp file for the duration of one
# command and removes it afterwards; nothing plaintext touches the tree.
SOPS_FILE := secrets.sops.tfvars.json
WITH_SECRETS := sops exec-file --no-fifo $(SOPS_FILE)

init:
	tofu init

fmt:
	tofu fmt -recursive

validate:
	tofu validate

plan:
	$(WITH_SECRETS) 'tofu plan -input=false -var-file={}'

apply:
	$(WITH_SECRETS) 'tofu apply -input=false -var-file={}'

# Reviewed apply, for anything without a terminal (CI, an agent session): save
# the plan, read it, apply that exact file. Applying a saved plan asks no
# question because the review already happened, and it cannot drift from what
# was read, where a bare `apply` plans again. The plan file holds the decrypted
# variables in plaintext: it is created private (umask 077), ignored by git and
# removed after the apply, whether or not the apply succeeds.
plan-out:
	umask 077 && $(WITH_SECRETS) 'tofu plan -input=false -var-file={} -out=tfplan'

apply-plan:
	@test -f tfplan || { echo "no tfplan: run 'make plan-out' and read it first"; exit 1; }
	tofu apply -input=false tfplan; rc=$$?; rm -f tfplan; exit $$rc

# Lifecycle smoke test: the disposable test VM plus its Pi-hole record. A plain
# `make apply` afterwards removes both again (create_test_vm defaults to false).
smoke-plan:
	$(WITH_SECRETS) 'tofu plan -input=false -var-file={} -var create_test_vm=true'

smoke-apply:
	$(WITH_SECRETS) 'tofu apply -input=false -var-file={} -var create_test_vm=true'

destroy:
	$(WITH_SECRETS) 'tofu destroy -input=false -var-file={}'

secrets-edit:
	sops $(SOPS_FILE)

# Fails if any value in the secrets file is not an ENC[...] ciphertext.
secrets-check:
	@python3 -c 'import json,sys; d=json.load(open("$(SOPS_FILE)")); bad=[k for k,v in d.items() if k!="sops" and not str(v).startswith("ENC[")]; sys.exit("plaintext values: %s" % bad if bad else 0)' && echo "$(SOPS_FILE): all values encrypted"
