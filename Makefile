GO ?= go
GOLANGCI_LINT ?= golangci-lint
NILAWAY ?= nilaway

# Build against the versions in go.mod, not a surrounding go.work.
export GOWORK := off

.DEFAULT_GOAL := check

.PHONY: deps-update tidy tidy-check fmt testdata update-golden build test lint check install

TESTDATA := generate/route/testdata

# GOPRIVATE skips the module proxy, which lags behind freshly pushed tags.
deps-update: export GOPRIVATE := github.com/go-sphere/*
deps-update:
	$(GO) mod tidy
	$(GO) list -m -f '{{if not (or .Main .Indirect .Replace)}}{{.Path}}{{end}}' all | xargs -r $(GO) get -u
	$(GO) mod tidy

tidy:
	$(GO) mod tidy

# Changes nothing: fails if go.mod or go.sum is not tidy.
tidy-check:
	$(GO) mod tidy -diff

fmt:
	$(GOLANGCI_LINT) fmt --no-config --enable gofmt --enable goimports

# Compile the test fixtures into committed descriptor sets. Only this target
# needs buf; `go test` runs against the committed *.pb files.
#
# buf resolves dependencies from $(TESTDATA)/buf.lock (no vendored protos),
# emits a FileDescriptorSet that bundles every import (so protogen can resolve
# them), and keeps source info by default so proto comments survive into the
# generated Go doc comments.
testdata:
	@mkdir -p $(TESTDATA)/pb
	@for p in $(TESTDATA)/proto/*.proto; do \
		name=$$(basename $$p .proto); \
		echo "building $$p -> $(TESTDATA)/pb/$$name.pb"; \
		buf build $(TESTDATA) --path $$p --as-file-descriptor-set \
			-o $(TESTDATA)/pb/$$name.pb || exit 1; \
	done

# Scoped to the route package: it is the only one that defines -update-golden, so
# passing the flag to ./... would fail the other test binaries.
update-golden: testdata
	$(GO) test ./generate/route/ -run TestGolden -update-golden

build:
	$(GO) build ./...

test: testdata
	$(GO) test ./...

lint:
	$(GOLANGCI_LINT) fmt --no-config --enable gofmt --enable goimports --diff
	$(GO) vet ./...
	$(GOLANGCI_LINT) run --no-config
	$(NILAWAY) -include-pkgs="$$($(GO) list -m)" ./...

check: tidy-check lint test

install:
	$(GO) install .
