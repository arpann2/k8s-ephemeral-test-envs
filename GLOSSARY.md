# Ephemeral Test Environment Platform

This context covers provisioning and destroying disposable environments for a workload, and the identities and artifacts that connect a workload to an environment.

## Language

**Workload**:
The application whose behaviour is tested inside an environment.
_Avoid_: App, service, demo app

**Workload repository**:
The repository that owns the workload's source code and publishes its container images.
_Avoid_: Dev repo, application repo

**Platform repository**:
The repository that defines the cluster, the shared identity provider, and environment provisioning for workloads.
_Avoid_: Deployment repo, DevOps repo, infra repo

**Cluster**:
The Kubernetes installation that hosts the platform and its environments.
_Avoid_: Server, machine, host

**Environment**:
An isolated deployment of a workload with its own network endpoint and its own identity-provider client.
_Avoid_: Instance, stack, deployment

**Ephemeral test environment**:
An environment created for a specific test run or pull request and destroyed once it is no longer needed.
_Avoid_: Preview environment, temporary environment, staging

**Pull request environment**:
An ephemeral test environment whose identity is a pull request number, named `pr-<number>`.
_Avoid_: Review app, PR env

**Environment client**:
The identity-provider registration that lets one environment authenticate its users.
_Avoid_: OAuth client, app registration

**Image**:
An immutable container artifact built from one workload commit.
_Avoid_: Docker image, build artifact

**Runner**:
The GitHub Actions agent that executes platform workflows against the cluster.
_Avoid_: CI server, build machine

**Teardown**:
The act of destroying an environment and every external resource created for it.
_Avoid_: Cleanup, deletion

**Orphan**:
An external resource that remains after its environment has been destroyed.
_Avoid_: Leak, leftover
