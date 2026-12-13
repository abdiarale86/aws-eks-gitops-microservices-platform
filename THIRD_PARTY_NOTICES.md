# Third-Party Notices

## Online Boutique Microservices Application

The application source code under `src/` and the shared gRPC definitions
under `protos/` are based on Google's Online Boutique microservices demo.

Source repository used for this project:

https://github.com/laxmikantagiri/Production-Grade_GitOps-Driven_Microservices-Demo

Imported commit: `d2e4dbd` of https://github.com/GoogleCloudPlatform/microservices-demo
(`main`, 2026-12-11). `src/` was re-synced from Google's upstream to pick up
patched dependencies and base images after the Trivy gate blocked the earlier
import for fixable CRITICAL vulnerabilities.


The imported application code is licensed under the Apache License 2.0.
See the LICENSE file in this repository.

The AWS infrastructure, Terraform modules, GitOps configuration, Helm
configuration, CI/CD workflows, security controls, observability setup,
and production-readiness improvements are being developed separately as
part of this portfolio project.
