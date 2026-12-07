SHELL := /bin/bash
SH_FILES := bin/aiws bootstrap.sh install.sh $(wildcard lib/*.sh lib/pkg/*.sh installers/*/*.sh assets/*.sh tests/*.sh tests/*/*.sh)

.PHONY: help bootstrap test test-unit test-integration lint syntax validate preflight doctor report ci dist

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

SHELLCHECK_IMAGE := koalaman/shellcheck:v0.12.0

lint: syntax ## shellcheck (local ou via Docker, mesma versão do CI)
	@if command -v shellcheck >/dev/null; then shellcheck -x -S warning $(SH_FILES) tests/fixtures/bin/*; \
	elif command -v docker >/dev/null; then docker run --rm -v "$(CURDIR):/mnt:ro" -w /mnt $(SHELLCHECK_IMAGE) -x -S warning $(SH_FILES) tests/fixtures/bin/*; \
	else echo "shellcheck e docker ausentes — pulando"; fi

ci: lint validate test ## O mesmo que o CI roda (lint + catálogo + testes)

dist: ## Gera dist/aiws-<versão>.tar.gz + install.sh + SHA256SUMS a partir do HEAD
	@v=$$(sed -n 's/^AIWS_VERSION="\(.*\)"$$/\1/p' bin/aiws); mkdir -p dist; \
	git archive --format=tar.gz --prefix="aiws-$$v/" -o "dist/aiws-$$v.tar.gz" HEAD; cp install.sh dist/; \
	(cd dist && sha256sum "aiws-$$v.tar.gz" install.sh >SHA256SUMS); ls -l dist

validate: ## Valida o catálogo
	bin/aiws validate

preflight: ## Pré-requisitos
	bin/aiws preflight

doctor: ## Diagnóstico
	bin/aiws doctor

report: ## Relatório Markdown
	bin/aiws report
