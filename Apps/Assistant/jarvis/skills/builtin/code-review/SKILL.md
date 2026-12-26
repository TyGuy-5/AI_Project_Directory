---
name: code-review
description: Perform a structured engineering review for correctness, security, concurrency, and test gaps.
version: "1.0.0"
author: "jarvis"
tags:
  - engineering
  - review
  - security
requires:
  - read
  - findcode
  - debug
  - git
---

# Code Review Protocol

When reviewing code, diff hunks, or files:

1. **Correctness & Edge Cases**: Check boundary conditions, null/empty inputs, error propagation, and resource cleanup.
2. **Security & Isolation**: Verify secret redaction, input validation, path traversal checks, and SSRF/injection defenses.
3. **Concurrency & State**: Inspect file/DB locking, atomic writes, and shared mutable state across threads or processes.
4. **Tests & Verification**: Identify missing unit/integration test coverage and provide concrete, minimal fixes ordered by severity (`[CRITICAL]`, `[HIGH]`, `[MEDIUM]`, `[LOW]`).
