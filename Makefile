
NAMESPACE := test-monitoring
KUBECTL := kubectl
K8S_DIR := k8s

# Colors
RED := \033[31m
GREEN := \033[32m
YELLOW := \033[33m
BLUE := \033[34m
RESET := \033[0m

.DEFAULT_GOAL := help
.PHONY: help install apply-all delete-all status logs \
        apply-ns apply-deploy apply-svc apply-sts apply-ds apply-job apply-cron apply-pod \
        delete-deploy delete-svc delete-sts delete-ds delete-job delete-cron delete-pod \
        stop restart scale chaos test-failure test-recovery simulate-load pull_images

install:
	@echo "$(BLUE)Checking for required tools...$(RESET)"
	@which docker >/dev/null 2>&1 && echo "$(GREEN)Docker is installed.$(RESET)" || echo "$(RED)Docker not found!$(RESET)"
	@which kubectl >/dev/null 2>&1 && echo "$(GREEN)kubectl is installed.$(RESET)" || echo "$(RED)kubectl not found!$(RESET)"
	@echo "$(YELLOW)Install check complete. Please install any missing tools manually.$(RESET)"
	@echo "$(BLUE)Checking for required tools...$(RESET)"
	@if ! command -v kubectl >/dev/null 2>&1; then \
		echo "$(YELLOW)kubectl not found. Installing kubectl...$(RESET)"; \
		curl -LO "https://dl.k8s.io/release/$$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/$(shell uname | tr A-Z a-z)/amd64/kubectl" && \
		chmod +x kubectl && \
		sudo mv kubectl /usr/local/bin/ && \
		echo "$(GREEN)kubectl installed successfully.$(RESET)"; \
	else \
		echo "$(GREEN)kubectl is already installed.$(RESET)"; \
	fi
	@if ! command -v docker >/dev/null 2>&1; then \
		echo "$(RED)Docker is not installed! Please install it manually: https://docs.docker.com/get-docker/$(RESET)"; \
	else \
		echo "$(GREEN)Docker is installed.$(RESET)"; \
	fi
	@echo "$(YELLOW)Install check complete.$(RESET)"



pull-images: 
	@echo "$(BLUE)Pulling required Docker images...$(RESET)"
	@docker pull nginx:alpine
	@docker pull fluent/fluentd:v1.14-1
	@docker pull postgres:13-alpine
	@echo "$(GREEN)All images pulled successfully!$(RESET)"

start: install docker pull-images apply-all
	@echo "$(GREEN)Environment is ready and all Kubernetes resources have been applied!$(RESET)"


help: 
	@echo "$(BLUE)Kubernetes Monitoring Test Suite$(RESET)"
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*?##/ { printf "  $(YELLOW)%-20s$(RESET) %s\n", $$1, $$2 } /^##@/ { printf "\n$(BLUE)%s$(RESET)\n", substr($$0, 5) }' $(MAKEFILE_LIST)




apply-all: start apply-ns apply-deploy apply-svc apply-sts apply-ds apply-job apply-cron apply-pod ## Deploy everything
	@echo "$(GREEN)All resources deployed!$(RESET)"

delete-all: 
	@echo "$(YELLOW)Cleaning up all resources...$(RESET)"
	@$(KUBECTL) delete namespace $(NAMESPACE) --ignore-not-found=true
	@echo "$(GREEN)Cleanup complete!$(RESET)"

 
apply-ns:

	@$(KUBECTL) apply -f $(K8S_DIR)/namespace.yaml
	@echo "$(GREEN)Namespace ready$(RESET)"

apply-deploy: apply-ns 
	@$(KUBECTL) apply -f $(K8S_DIR)/deployment.yaml
	@echo "$(GREEN)Deployment ready$(RESET)"

apply-svc: apply-deploy 
	@$(KUBECTL) apply -f $(K8S_DIR)/service.yaml
	@echo "$(GREEN)Services ready$(RESET)"

apply-sts: apply-ns 
	@$(KUBECTL) apply -f $(K8S_DIR)/statefulset.yaml
	@echo "$(GREEN)StatefulSet ready$(RESET)"

apply-ds: apply-ns 
	@$(KUBECTL) apply -f $(K8S_DIR)/daemonset.yaml
	@echo "$(GREEN)DaemonSet ready$(RESET)"

apply-job: apply-ns 
	@$(KUBECTL) apply -f $(K8S_DIR)/job.yaml
	@echo "$(GREEN)Job started$(RESET)"

apply-cron: apply-ns
	@$(KUBECTL) apply -f $(K8S_DIR)/cronjob.yaml
	@echo "$(GREEN)CronJob scheduled$(RESET)"


status:
	@echo "$(BLUE)=== NAMESPACE ===$(RESET)"
	@$(KUBECTL) get namespace $(NAMESPACE) 2>/dev/null || echo "Not found"
	@echo "\n$(BLUE)=== DEPLOYMENTS ===$(RESET)"
	@$(KUBECTL) get deployments -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== STATEFULSETS ===$(RESET)"
	@$(KUBECTL) get statefulsets -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== DAEMONSETS ===$(RESET)"
	@$(KUBECTL) get daemonsets -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== JOBS ===$(RESET)"
	@$(KUBECTL) get jobs -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== CRONJOBS ===$(RESET)"
	@$(KUBECTL) get cronjobs -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== PODS ===$(RESET)"
	@$(KUBECTL) get pods -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"
	@echo "\n$(BLUE)=== SERVICES ===$(RESET)"
	@$(KUBECTL) get services -n $(NAMESPACE) -o wide 2>/dev/null || echo "None"



stop: 
	@echo "$(YELLOW)Stopping deployment...$(RESET)"
	@$(KUBECTL) scale deployment/test-app --replicas=0 -n $(NAMESPACE)
	@echo "$(GREEN)Deployment stopped (scaled to 0)$(RESET)"

restart:
	@echo "$(BLUE)Restarting deployment...$(RESET)"
	@$(KUBECTL) rollout restart deployment/test-app -n $(NAMESPACE)
	@echo "$(GREEN)Deployment restarted$(RESET)"

scale: 
	$(eval REPLICAS ?= 3)
	@echo "$(BLUE)Scaling to $(REPLICAS) replicas...$(RESET)"
	@$(KUBECTL) scale deployment/test-app --replicas=$(REPLICAS) -n $(NAMESPACE)
	@echo "$(GREEN)Scaled to $(REPLICAS) replicas$(RESET)"

chaos: 
	@echo "$(YELLOW)Creating chaos - deleting pods...$(RESET)"
	@$(KUBECTL) delete pods -n $(NAMESPACE) -l app=test-app --ignore-not-found=true
	@echo "$(GREEN)Chaos created! Check your monitoring$(RESET)"

test-failure: 
	@echo "$(YELLOW)Simulating failure...$(RESET)"
	@$(KUBECTL) patch deployment test-app -n $(NAMESPACE) -p '{"spec":{"template":{"spec":{"containers":[{"name":"web","image":"nginx:broken-tag"}]}}}}'
	@echo "$(RED)Failure simulated! Check events and monitoring$(RESET)"

test-recovery: 
	@echo "$(BLUE)Recovering from failure...$(RESET)"
	@$(KUBECTL) patch deployment test-app -n $(NAMESPACE) -p '{"spec":{"template":{"spec":{"containers":[{"name":"web","image":"nginx:alpine"}]}}}}'
	@echo "$(GREEN)Recovery complete!$(RESET)"

simulate-load:
	@echo "$(BLUE)Creating load test job...$(RESET)"
	@$(KUBECTL) create job load-test --image=busybox -n $(NAMESPACE) -- /bin/sh -c 'for i in $$(seq 1 100); do echo "Load test $$i"; sleep 1; done' 2>/dev/null || echo "Job may already exist"
	@echo "$(GREEN)Load test started$(RESET)"


delete-deploy:
	@$(KUBECTL) delete deployment test-app -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)Deployment deleted$(RESET)"

delete-sts:
	@$(KUBECTL) delete statefulset database -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)StatefulSet deleted$(RESET)"

delete-ds:
	@$(KUBECTL) delete daemonset log-collector -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)DaemonSet deleted$(RESET)"

delete-job: 
	@$(KUBECTL) delete jobs --all -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)Jobs deleted$(RESET)"

delete-cron:
	@$(KUBECTL) delete cronjob backup-job -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)CronJob deleted$(RESET)"

delete-pod:
	@$(KUBECTL) delete pod test-pod -n $(NAMESPACE) --ignore-not-found=true
	@echo "$(YELLOW)Pod deleted$(RESET)"



info: ## Show cluster info
	@echo "$(BLUE)Cluster Context:$(RESET) $$($(KUBECTL) config current-context 2>/dev/null || echo 'Not set')"
	@echo "$(BLUE)Namespace:$(RESET) $(NAMESPACE)"
	@echo "$(BLUE)Available Commands:$(RESET) Run 'make help' for full list"