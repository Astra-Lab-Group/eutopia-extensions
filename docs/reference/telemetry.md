# Traces and metrics

What a running instance did, in a form that can be read afterwards. A trace follows one
work through the instance — the call it made, the tool it ran, the step it took — and a
metric is a number about the instance taken at a point in time.

Telemetry observes. It does not decide, does not retry, and does not change what an
instance does: a metric that says a step was slow does not make the next one faster, and
a trace that records a failure does not attempt to fix it.

## Scope

This document covers what a trace and a metric record, how the record differs from the
session, and where the record goes. It does not cover what a session records — that is the
session's — nor whether a record may be sent, which is the composition's.

## What is recorded is what happened

The record is of the work as it ran, not as it was planned. A step that was expected to
call one tool and called another is recorded as calling the other.

## The record is separate from the session

A session records what the model saw and what it did — the turns, the tools, the results.
Telemetry records what the instance did to serve them. They are different records kept for
different reasons, and neither is derived from the other: reading the session back does
not produce telemetry, and telemetry does not contain the model's reasoning.

## What a record is

**A record is a typed event: a name, fields, and when it happened.** An event says what
happened in words of the deployment's own vocabulary — `(event (name . step) (fields . ...)
(at . t))`. It is not an OpenTelemetry span, and it is not a tree: a trace is the list of
events that followed one work, in order.

**An OpenTelemetry exporter is a sink, not this component.** A deployment that wants OTLP
puts a sink that speaks OTLP in its composition; `telemetry` does not know what a span is.
The same holds for any other backend — what goes out is the event as recorded.

## Where the record goes is a value

A deployment that wants traces sent somewhere says so in its composition, the way it names
its tools. A deployment that wants none says so too. There is no default destination the
harness picks on its own, and a deployment that has said where records go can say so
without the harness knowing what a trace is.

**The destination is a procedure: a sink.** It is handed the events and does what the
deployment chose — write a file, send an OTLP batch, print. The sink is the whole of the
destination; nothing else in this component knows a destination exists.

## Who hands it a record

**The deployment's wiring hands this component a record; the component decides nothing about
when.** A turn's outcome is known where the turn is driven — not here — so that layer is what
measures and hands over `(name . turn)` with the session and the state it ended in. A
deployment that carries this component records its turns; one that does not carries no
component and records nothing.

**A sink that fails does not change the turn.** "Telemetry observes. It does not decide, does
not retry, and does not change what an instance does": a sink that throws is the sink's
failure, and the work it was observing has already finished.

## What telemetry does not do

It does not decide what to record beyond what its declaration names. A trace is of the
work named in it; a metric is of the quantity named in it. Neither grows to cover
something the composition did not ask for.

It does not withhold a record because the work was sensitive. Whether a record may be
sent where it is sent is a composition decision, made where the other values that
sensitive work depends on are decided.

## Composition

`telemetry` is named in the composition alongside what it observes, so a deployment that
wants no record of its own instance does not carry it.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can be observed. `telemetry`
ships with the harness, and it has no "disabled" configuration — a deployment that wants
no record names no destination, rather than switching the component off.
