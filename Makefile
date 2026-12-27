# local settings, not committed (e.g. SITE_URL=https://app.example.com)
-include local.mk
export SITE_URL

.PHONY: install setup run ssh deploy test verify stop start destroy bill status clean clean-all

install:
	uv sync

# create/update the VM
setup:
	./setup.sh

# local dev server on http://localhost:8000
run:
	uv run uvicorn highscore.main:create_app --factory --reload

ssh:
	./ssh.sh

deploy: test
	./deploy.sh

test:
	uv run pytest -q

# check the live VM still has free-tier settings
verify:
	./verify.sh

stop:
	./vm.sh stop

start:
	./vm.sh start

# delete the VM, disk, address and network (asks first)
destroy:
	./vm.sh destroy

# health and cost factors of the VM
status:
	./status.sh

# this month's charges (needs the BigQuery billing export)
bill:
	./bill.sh

clean:
	rm -rf .venv .pytest_cache src/*.egg-info scores.db
	find src tests -name __pycache__ -exec rm -rf {} +

clean-all: clean
	-docker image rm highscore
