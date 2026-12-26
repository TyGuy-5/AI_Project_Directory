---
name: incident-triage
description: Rapidly diagnose service failures, inspect logs/ports/processes, and propose safe containment steps.
version: "1.0.0"
author: "jarvis"
tags:
  - operations
  - debugging
  - incident
requires:
  - diagnostics
  - sysinfo
  - ports
  - read
---

# Incident Triage Protocol

When investigating an operational failure or degraded subsystem:

1. **Scope & Impact**: Identify which service, port, process, or file path is failing and whether the blast radius is local or external.
2. **Evidence Gathering**: Capture exact error messages, exit codes, port bindings, and recent configuration or git changes.
3. **Root Cause & Mitigation**: Formulate a testable hypothesis, recommend the least-destructive remediation first, and verify recovery with a concrete health check.
