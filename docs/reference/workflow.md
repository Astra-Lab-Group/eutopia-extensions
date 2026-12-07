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
