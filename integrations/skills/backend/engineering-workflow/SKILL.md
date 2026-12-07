---
name: engineering-workflow
description: Working loop for non-trivial software changes - plan before coding, prove the change works before calling it done, keep the fix simple and find the root cause, and turn user corrections into written lessons. Use when starting a task with 3 or more steps or an architectural decision, when fixing a bug, before reporting a task as complete, and right after the user corrects your work.
metadata:
  version: "1.0.0"
  origin: "Adapted from the CLAUDE.md of piomin/claude-ai-spring-boot (d87e7a3, Apache-2.0)"
---

# Engineering Workflow

Standing rules for how to work, whatever the stack. The project's own `CLAUDE.md` / `AGENTS.md` wins where it says otherwise.

## Core Principles

- **Simplicity first.** Make every change as simple as possible and touch as little code as possible.
- **No laziness.** Find the root cause. No temporary fixes, no silenced tests, no swallowed exceptions.

## 1. Plan Before Code

- Plan first for any task with 3 or more steps or an architectural decision. Use the agent's plan mode when it has one.
- Write the plan as concrete steps, with the files to change and how each step is verified.
- Resolve ambiguity before writing code. Ask when the answer changes the design.
- Plan the verification too, not only the build.
- Skip the plan for small, obvious changes.

## 2. Verify Before Done

- Never report a task as complete without evidence that it works.
- Run the tests that cover the change and read the result. Run the build when the change touches it.
- For a bug: reproduce it first, then show it is gone with the same check.
- For a performance fix: measure before and after with the same check (for example query count or latency).
- When relevant, compare behavior with the main branch.
- Report what was run and the result. If a check was not run or failed, say so.
- Ask: "Would a staff engineer approve this diff?"

## 3. Demand Elegance, Balanced

- For a non-trivial change, pause once before presenting it and ask: "Is there a simpler or more elegant way?"
- If a fix feels hacky, redo it knowing what you know now.
- Do not add abstractions that have no second use: an interface with one implementation, a factory that only calls `new`, a layer that only forwards calls.
- Skip this step for simple, obvious fixes. Do not over-engineer.

## 4. Learn From Corrections

- After the user corrects your work, write the lesson as a short rule that prevents the same mistake.
- Record it in the project's lessons file: `tasks/lessons.md`, or the file named in `CLAUDE.md` / `AGENTS.md`. If the project has no lessons file, propose creating `tasks/lessons.md` and create it only when the user agrees.
- If the session has a memory tool for project rules, the user can choose it instead of the file.
- One rule per lesson: what to do, when, and why. Merge duplicates. Delete rules that turn out wrong.
- At the start of a session in a project with a lessons file, read it before you start the task.
