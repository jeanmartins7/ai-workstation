SHELL := /bin/bash
SH_FILES := bin/aiws bootstrap.sh $(wildcard lib/*.sh lib/pkg/*.sh installers/*/*.sh assets/*.sh tests/*.sh tests/*/*.sh)

.PHONY: help bootstrap test test-unit test-integration lint syntax validate preflight doctor report

help: ## Lista os alvos
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-18s %s\n", $$1, $$2}'

bootstrap: ## Cria ~/.local/bin/aiws e roda o preflight
	./bootstrap.sh

test: syntax validate ## Roda todos os testes
	tests/run.sh

test-unit: ## Testes unitários
	tests/run.sh unit

test-integration: ## Testes de integração (HOME descartável, stubs, sem rede)
	tests/run.sh integration

syntax: ## bash -n em todos os scripts
	@for f in $(SH_FILES); do bash -n "$$f" || exit 1; done; echo "sintaxe ok"

lint: syntax ## shellcheck (pacote shellcheck/ShellCheck da sua distro)
	@if command -v shellcheck >/dev/null; then shellcheck -x -S warning $(SH_FILES); else echo "shellcheck não instalado — pulando"; fi

validate: ## Valida o catálogo
	bin/aiws validate

preflight: ## Pré-requisitos
	bin/aiws preflight

doctor: ## Diagnóstico
	bin/aiws doctor

report: ## Relatório Markdown
	bin/aiws report
