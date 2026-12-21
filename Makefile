SHELL := /bin/sh
.DEFAULT_GOAL := help

GO ?= go
FLUTTER ?= flutter
PYTHON ?= python3
DART ?= dart
COMPOSE ?= docker compose
BUILD_DIR := $(CURDIR)/.build
DIST_DIR := $(CURDIR)/dist
DEMO_PORT ?= 8081
export API_PORT ?= 18080
LOCAL_DSN := host='$(BUILD_DIR)/postgres' port=15438 dbname=cardholder user=cardholder sslmode=disable
POSTMAN ?= postman
export API_BASE_URL ?=
IOS_DEVICE ?= ios
ANDROID_DEVICE ?= android

###########################################################
#                      Tool versions                      #
###########################################################

GREMLINS_VERSION := v0.6.0
MUTATION_WORKERS ?= 2
GREMLINS := $(BUILD_DIR)/bin/gremlins

###########################################################
#                    Everyday commands                    #
###########################################################

.PHONY: help setup run down logs db-up run-api run-ios run-android run-demo
help: ## Show available commands
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_-]+:.*## / {printf "  %-22s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Fetch Go and Flutter dependencies
	cd backend && $(GO) mod download
	cd mobile && $(FLUTTER) pub get

run: ## Start the API and PostgreSQL using Docker Compose
	$(COMPOSE) up --build --wait

down: ## Stop the local containers and keep the data
	$(COMPOSE) down

logs: ## Follow API and database logs
	$(COMPOSE) logs --follow

db-up: ## Start the local PostgreSQL container
	$(COMPOSE) up -d --wait db

.PHONY: run-local local-db-up local-db-down
local-db-up: ## Start an isolated PostgreSQL cluster on a private Unix socket
	sh scripts/local-postgres.sh up

local-db-down: ## Stop the local PostgreSQL cluster without deleting data
	sh scripts/local-postgres.sh down

run-local: local-db-up build-api ## Start the API and PostgreSQL without Docker
	DATABASE_URL="$(LOCAL_DSN)" HTTP_ADDR="127.0.0.1:$(API_PORT)" "$(BUILD_DIR)/bin/cardholder"

run-api: ## Run Go locally using DATABASE_URL from the environment
	cd backend && HTTP_ADDR="$${HTTP_ADDR:-127.0.0.1:$(API_PORT)}" $(GO) run ./cmd/server

run-ios: ## Run on an iOS simulator or IOS_DEVICE
	cd mobile && $(FLUTTER) run -d "$(IOS_DEVICE)" --dart-define="API_BASE_URL=$(or $(API_BASE_URL),http://127.0.0.1:$(API_PORT))"

run-android: ## Run on an Android emulator or ANDROID_DEVICE
	cd mobile && $(FLUTTER) run -d "$(ANDROID_DEVICE)" --dart-define="API_BASE_URL=$(or $(API_BASE_URL),http://10.0.2.2:$(API_PORT))"

DEMO_CMD = $(PYTHON) scripts/serve_demo.py "$(DEMO_PORT)"

run-demo: build-web ## Start the local mock demo and open it in the default browser
ifneq (,$(findstring n,$(filter-out --%,$(firstword $(MFLAGS)))))
	$(DEMO_CMD)
else
# GNU Make 3.81 waits for a regular recipe on a parent-only SIGINT.
# A shell expansion lets make exit, so the server can detect its disappearance.
	@exit $(shell $(DEMO_CMD) "$$PPID" >&2; echo $$?)
endif

###########################################################
#                     Build and export                    #
###########################################################

.PHONY: build-api build-web build-apk build-aab build-ios check-release-url check-android-signing package-demo
build-api: ## Build the Go executable
	mkdir -p "$(BUILD_DIR)/bin"
	cd backend && $(GO) build -trimpath -o "$(BUILD_DIR)/bin/cardholder" ./cmd/server

build-web: ## Build the self-contained Flutter Web demo
	cd mobile && $(FLUTTER) build web --release --no-web-resources-cdn --dart-define=DEMO_MODE=true

build-apk: check-release-url check-android-signing ## Build an Android APK (requires API_BASE_URL)
	cd mobile && $(FLUTTER) build apk --release --dart-define="API_BASE_URL=$(API_BASE_URL)"

build-aab: check-release-url check-android-signing ## Build an Android App Bundle (requires API_BASE_URL)
	cd mobile && $(FLUTTER) build appbundle --release --dart-define="API_BASE_URL=$(API_BASE_URL)"

build-ios: check-release-url ## Compile iOS without signing (requires Xcode and API_BASE_URL)
	cd mobile && $(FLUTTER) build ios --release --no-codesign --dart-define="API_BASE_URL=$(API_BASE_URL)"

check-android-signing:
	@test -s mobile/android/key.properties || { echo "Configure mobile/android/key.properties for release signing"; exit 2; }

check-release-url:
	cd mobile && $(DART) tool/check_origin.dart

package-demo: build-web ## Export only the offline demo and its local launch instructions
	$(PYTHON) scripts/package_demo.py mobile/build/web "$(DIST_DIR)/kartholder-demo.zip"

###########################################################
#                      Quality checks                     #
###########################################################

.PHONY: format lint test test-go test-flutter test-demo test-integration coverage mutation
format: ## Format Go and Dart sources
	cd backend && $(GO) fmt ./...
	cd mobile && $(DART) format lib test tool

lint: ## Run Go vet and Flutter analyzer
	cd backend && $(GO) vet ./...
	cd mobile && $(FLUTTER) analyze

test: test-go test-flutter test-demo test-api-docs ## Run Go, Flutter, demo launcher and API documentation tests

test-go: ## Run Go unit tests with the race detector
	cd backend && $(GO) test -short -race -count=1 ./...

test-flutter: ## Run Flutter tests
	cd mobile && $(FLUTTER) test

test-demo: ## Check browser launch and port release when an IDE stops make
	$(PYTHON) -m unittest scripts.test_serve_demo

test-integration: ## Test on a private local cluster or TEST_DATABASE_URL
	@if [ -z "$$TEST_DATABASE_URL" ]; then $(MAKE) local-db-up; fi
	mkdir -p "$(BUILD_DIR)/coverage"
	cd backend && TEST_DATABASE_URL="$${TEST_DATABASE_URL:-$(LOCAL_DSN)}" \
		$(GO) test -race -count=1 -coverpkg=./... -coverprofile="$(BUILD_DIR)/coverage/integration.out" ./...

POSTMAN_RUN = $(POSTMAN) collection run docs/cardholder.postman_collection.json --working-dir "$(CURDIR)/docs" --env-var "baseUrl=http://127.0.0.1:$(API_PORT)"

.PHONY: test-api-docs test-api demo-api test-client
test-api-docs: ## Check OpenAPI examples against the Postman demo offline
	$(PYTHON) -m unittest scripts.test_api_docs

demo-api: test-api-docs ## Run only the successful Postman workflow
	$(POSTMAN_RUN) -i "Демонстрация"

test-api: test-api-docs ## Run all Postman checks against the running local API
	$(POSTMAN_RUN)

test-client: ## Exercise the Flutter REST client against the running local API
	cd mobile && $(FLUTTER) test --dart-define="TEST_API=http://127.0.0.1:$(API_PORT)" test/live_api_test.dart

coverage: ## Write Go and Flutter coverage reports
	mkdir -p "$(BUILD_DIR)/coverage"
	cd backend && $(GO) test -race -short -count=1 -coverpkg=./... -coverprofile="$(BUILD_DIR)/coverage/go.out" ./...
	cd backend && $(GO) tool cover -func="$(BUILD_DIR)/coverage/go.out"
	cd mobile && $(FLUTTER) test --coverage
	cp mobile/coverage/lcov.info "$(BUILD_DIR)/coverage/flutter.lcov"

$(GREMLINS):
	mkdir -p "$(BUILD_DIR)/bin"
	GOBIN="$(BUILD_DIR)/bin" $(GO) install github.com/go-gremlins/gremlins/cmd/gremlins@$(GREMLINS_VERSION)

mutation: $(GREMLINS) ## Run Gremlins on API and business rules
	mkdir -p "$(BUILD_DIR)/coverage"
	cd backend && "$(GREMLINS)" unleash --integration --workers "$(MUTATION_WORKERS)" \
		--coverpkg './internal/api,./internal/service' \
		-E '(^|/)cmd/' -E '(^|/)migrations/' -E '(^|/)internal/repository/' \
		--output "$(BUILD_DIR)/coverage/gremlins.json"

###########################################################
#                      Documentation                      #
###########################################################

.PHONY: docs screens api-examples
api-examples: ## Regenerate the saved Postman examples and corresponding OpenAPI variants
	$(PYTHON) scripts/generate_api_examples.py

screens: ## Capture all mock screens with Flutter
	cd mobile && $(FLUTTER) test tool/screens.dart

docs: api-examples ## Refresh and validate the OpenAPI and Postman examples
	$(MAKE) test-api-docs
