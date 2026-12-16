# Multi-step workflow

A workflow is a sequence of steps a task runs, where each step names what it produces and
what it needs. The workflow does not interpret the steps: it runs them in the order they
declare, hands each one what its declaration asks for, and records what each produced.

A workflow is a value, not a file the harness reads. A deployment that wants one gives it
to the composition the way it gives any other value; there is no format the harness parses
and no directory it watches.

## Scope

This document covers what a step declares, the order a workflow runs in, and what happens
when a step fails. It does not cover what a step contains — that is the composition's —
nor when a workflow starts, which is `schedule`'s.

## What a step declares

What it needs and what it produces, in the same terms the rest of the composition uses.
A step that produces nothing a later step needs is legal; a step that needs something no
earlier step produced is a workflow that cannot run, and that is reported when the workflow
is built, not when it is half-run.

A step is a value: a name, the names it needs, the names it produces, and a procedure.

```scheme
(workflow-step
  (name scan)                 ;; what the workflow calls it
  (needs '())                 ;; the names it is handed
  (produces '(files))         ;; the names it produces
  (run (lambda (inputs) ...))) ;; (name . value) table of what it needs → table of what it produces
```

**`needs` and `produces` are names, not types.** A workflow is built from the same
vocabulary the composition uses; a name is what a step asks for and what it answers with.

**What a step produces is one table, shared by the workflow.** Every step's products join
it; a later step is handed only the entries its `needs` names. There is no other channel
between steps — no file, no session entry, no ambient state.

**A workflow starts with the entries it was given.** `workflow-build` and `workflow-run`
accept initial products: the names a first step may need come from there, and from then on
from what earlier steps produced.

## What a workflow is

```scheme
(workflow-make
  (name audit)
  (steps (list scan report)))   ;; a sequence: the declaration is the order
```

A workflow is a name and an ordered list of steps. It does not interpret a step: it calls
it in the order given, hands it what its declaration asks for, and records what it returned.

`workflow-build` checks every step's need against the names available before it — the
initial products plus earlier steps' products — and names what is missing:

```scheme
(workflow-unmet-needs workflow initial-products)   ;; => names, with the step that needed them
```

## What a run answers

```scheme
(workflow-run workflow initial-products)   ;; => a result value
```

| Field | Meaning |
|:--|:--|
| `status` | `ok` or `failed` |
| `products` | The table as it stands — what a reader sees was produced |
| `steps` | Per step: its name and what it produced |
| `failure` | When failed: the step's declaration and what the step reported |

A step that fails stops the run: what ran before it stands, what it did not produce is
absent, and the failure carries the step's declaration.

## What is recorded

**What a run produced is in its result, and that is all a caller sees.** The result is a
value; it is not proof over time.

**The audit record lives in the session record, and never on the surface.** A caller that
runs a workflow appends two entries to the session record — not projected to the model:

| Entry | Content |
|:--|:--|
| `workflow-run` | The workflow's name, its steps' declarations, the initial products |
| `workflow-end` | The result: status, what each step produced, the failure if any |

The two are a pair, and the run's identity links them. **`workflow` does not write them.**
The component is a value and a runner; the entry is the caller's, the way a tool call's
record entry is the loop's.

## Order is declared, not derived

The order of a workflow is what its declaration says. The harness does not infer it from
what steps consume and produce, and two steps with no dependency between them run in the
order given — the declaration is the only thing that decides, so two people reading the
same workflow read the same order.

## A step that fails stops the workflow

A workflow whose step fails does not continue past it. What the step produced before it
failed is recorded; what was not produced is absent. The failure is reported with the
step's declaration attached, so a reader can see which step failed and what it was meant
to do.

## What a workflow is not

It is not a second loop. The steps it runs are the steps the composition defines, and the
tools a step reaches are the tools the composition gives that step. A workflow cannot
grant a step a capability the composition did not.

It is not a schedule. A workflow runs when something starts it; when it runs again is the
business of `schedule`, which does not know what a workflow contains.

## Composition

`workflow` is named in the composition alongside the tools a step can use, so a deployment
that does not run multi-step work does not carry it.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can do multi-step work. `workflow`
ships with the harness, and it has no "disabled" configuration — a deployment that does
not run multi-step work does not switch it off, it simply gives no workflow to the task.
