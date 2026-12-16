# Work that starts at a time rather than on request

A schedule says when work should start: at a time, after an interval, or when something
else finishes. It does not decide what the work is — the work is whatever was named, and
the schedule is only the reason it starts when it does.

A schedule is a value in the composition. A deployment that wants one names it where it
names its tools; the harness does not read a schedule file and does not keep its own.

## Scope

This document covers when work starts, what a schedule does when it misses a time, and
what it does not know about the work it starts. It does not cover what the work does —
that is the work's — nor what a workflow contains, which is `workflow`'s.

## A schedule starts work, it does not perform it

When a schedule says it is time, the work is started the way any other work is started —
in an instance, with an instance's identity, subject to an instance's approvals. The
schedule does not perform the work itself and does not carry any authority to do so: it
can ask for work to be done, and whether it is done is the instance's answer, not the
schedule's.

## Missing a time does not mean the work is late

A schedule that could not start its work at the appointed time reports that. It does not
pretend the work ran, and it does not silently run it later at a moment of its own
choosing — when the work starts next is the schedule's own declaration or the operator's
decision, not an inference the harness makes.

## A schedule does not know what it schedules

It knows when, not what. A schedule that starts a workflow knows the workflow by the name
it was given; it does not inspect the workflow, does not know how many steps it has, and
cannot start it if the name is no longer in the composition.

## What a schedule answers

A schedule is a value of when, and one question. It holds no timer:

| Form | Says |
|:--|:--|
| at a time | The work starts at that time |
| after an interval | The work starts that long after it last did |
| when something finishes | The work starts when that other thing is done |

```scheme
(schedule-due? schedule now)   ;; => the names whose time has come, or '()
```

**The schedule does not wait.** Who holds a clock and asks the question is not this
component's business: a long-running thing — a backend, a daemon, a host — takes the
answer and asks the instance to start that work. The caller knows the schedule as a value;
the schedule knows neither who asked nor that it was asked at all.

**So the two halves meet at one function.** The schedule answers "when"; the thing that
waits supplies "now" and acts on the answer. Neither knows the other's identity, and the
waiting is not made part of this component — the same host waits for other long-running
matters too.

## What a schedule is not

It is not a command. When work starts is the schedule's business; what it does once it
starts is the work's.

It is not a workflow. A workflow is a sequence of steps; a schedule is a reason one
sequence begins. A workflow does not schedule itself, and a schedule does not sequence.

## Composition

`schedule` is named in the composition alongside the work it starts, so a deployment that
starts all of its work on request does not carry it.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can begin work without being
asked in that moment. `schedule` ships with the harness, and it has no "disabled"
configuration — a deployment that starts all of its work on request names no schedule,
rather than switching the component off.
