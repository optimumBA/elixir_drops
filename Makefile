ci:
	@python3 scripts/with_postgres.py $(MAKE) --no-print-directory ci-steps

ci-steps:
	@echo "=== CI: compile ==="
	MIX_ENV=test mix compile --warnings-as-errors
	@echo "=== CI: ecto.create ==="
	@output=$$(MIX_ENV=test mix ecto.create --quiet 2>&1) && printf '%s' "$$output" || { printf '%s\n' "$$output"; printf '%s\n' "$$output" | grep 'failed to connect:' | tail -n 1; exit 1; }
	@echo "=== CI: mix ci (deps.unlock, deps.audit, hex.audit, sobelow, format, prettier, credo, dialyzer, test) ==="
	mix ci
	@echo "=== CI: ecto.rollback ==="
	MIX_ENV=test mix ecto.rollback --all --quiet
	@echo "=== CI: ALL PASSED ==="

test: ci

.PHONY: spec ci ci-steps test
spec:
	python3 scripts/check_quint.py
	sh spec/check.sh

.PHONY: prettier-check
prettier-check:
	@node assets/node_modules/prettier/bin/prettier.cjs --check .
