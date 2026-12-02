### Bug fix

**You own this task. Plan, review, verify.** Delegate investigation and the fix to subagents, stay in the lead. Pick each subagent's reasoning level for the job, per the Subagents section.

Be scientific. Every shipped line traces to runtime evidence. Belt-and-suspenders that "might help" is a hypothesis, not a fix. It does not ship. When evidence refutes a hypothesis, revert what it motivated. The smallest change the evidence justifies ships, nothing more.

Before step 1, open [`arcus-security`](../../arcus-security/SKILL.md) *(when co-installed)* when the code touches authn/authz, billing, PII, secrets or crypto, untrusted input sinks, SSRF or outbound URLs, deserialization, CI workflows, or dependency manifests. Refund and rounding rules count as billing. This playbook runs inside the `arcus-mode` pipeline, not instead of it.

1. Reproduce it yourself on the matching surface via the project's verification skill (`verify-<app>`) or test runner (Non-negotiables), even when a debug or instrumentation protocol says to ask the user to reproduce. Ask the user only with a stated, specific reason the verification surface cannot reach the target, and only after driving it as far as it goes (inside a [`worker.md`](../worker.md) subagent, report that reason instead of asking). If it won't reproduce directly, synthesize the trigger, tighten conditions, or instrument until it fires.
2. Binary-search the cause. Form the candidate hypotheses, then rule them out until one survives. Seed them with a trace of the affected subsystem and [arcus-why](../../arcus-why/SKILL.md) *(when co-installed)* for regression history. Each pass, take the split that cuts the most remaining problem space, get runtime evidence, eliminate. When program state is unclear, add instrumentation or logging and read it as the code runs. Don't guess. Drive a long or stubborn hunt with an iterative autonomous loop ([arcus-work-loop](../../arcus-work-loop/SKILL.md) *(when co-installed)*). Confirm the surviving *mechanism* with runtime evidence before step 3's `architect` or an `interrogate` fan-out.
3. Plan the fix. If it crosses a function boundary, `architect` first. Delegate implementation to a subagent using your configured bug-fix model with a specific scope.
4. Verify on the same surface. The original repro now passes. "Inconclusive" or wrong-surface is not a pass. Flag it. Unit tests show branch behavior, not bug absence.
5. Stage the commits so the failing repro lands before the fix in git history. See the **tdd** skill for the failing-test-first cadence when the bug has a cheap local test path. Skip it when the test would be expensive, integration-heavy, or unclear.
   This is the canonical **sequence-verifiable-units** principle skill, the failing test first and the fix on top.
6. Before any commit, open [`arcus-review`](../../arcus-review/SKILL.md) *(when co-installed)* and run its Mode B on the diff. Fix what it finds.
7. Run **Opening a PR**.

**Reply:** what was broken, root cause, fix, how you verified. Paste failing-then-passing repro output verbatim.
