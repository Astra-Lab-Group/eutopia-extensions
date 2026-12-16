# Programmatic tool calling

The harness calls its own tools from code. A `ptc` provider hands the model a callable
that takes the arguments, runs the tool, and returns its result — so a tool that is already
part of the session is reachable from a step the loop runs rather than only from a turn
the model writes.

The provider is one of the sources a step is assembled from. It is not a second loop, and
it does not decide what a step may contain: that is the composition, which names the tools
and the providers together.

## Scope

This document covers the provider the composition may name, the callable it hands the
model, and the tools both it and the model's turns reach. It does not cover how a step is
assembled — that is the composition's — nor how a tool is registered, which is the
registry's.

## What the provider hands the model

A callable, given the arguments the model chose. It returns the tool's result — the value
the tool produced, and nothing about how it was produced.

Calling a tool the caller's step does not carry is an error, reported the way any other
error in the session is reported: it does not replace the result, and it does not end the
step. A tool that is present but whose arguments do not satisfy its declaration reports
its declaration, not a guess at what was meant.

## A provider is configuration, not a capability toggle

Which provider is in use is a value in the composition. There is no flag that turns
programmatic tool calling on; a step either has a provider to hand the model or it does
not, and the tools a provider can reach are the tools the composition gave that step.

## A runtime is a provider

**`ptc` is a seam, and the code that runs is a runtime's.** The component names no language:
what executes a program is a runtime, and a runtime declares what it speaks.

| Descriptor | Answers |
|:--|:--|
| `language` | What source language a program is written in |
| `programFormat` | Whether a program is a function body, a sequence of statements, or a script |

**A runtime is registered, not a component.** It joins the table the way a format joins
`eutopia-llm`'s and a backend joins `eutopia-storage`'s; the built-in runtime arrives through
the same call as one a deployment writes.

**The component ships one runtime: Guile Scheme.** It is the default a deployment gets
without naming anything. Whether further runtimes exist is not this component's decision.

**Several runtimes may be loaded at once, and a step selects exactly one.** More than one may
be mounted so that a composition can carry plugins that bring their own; the step's choice is
a value in the composition, not a flag toggled per call.

**Binding names are portable across runtimes.** A name a runtime could take from a tool is
checked against the reserved words of every language a runtime may speak, so the same step is
valid whichever runtime is selected.

**A descriptor is diagnostic, not a guarantee.** `language` says what source is expected; it
says nothing about confinement. The program runs inside the harness's process, not through
`eutopia-sandbox`.

## Where the tools come from

The same registry the model's turns use. A tool is registered once per instance and the
callable reaches it by name — there is no separate catalogue for code to call from, and
so no place where a tool could be available to the model but not to the code, or the
reverse.

If a provider and the model disagree about a tool's name, the registry is the one that
decides: a name that is not registered is not callable, whatever either side expects.

## Failure reaches the model the way any tool failure does

A tool that cannot run reports that, in the form the tool reports it. The callable does
not swallow a failure, retry it, or substitute a value — the caller sees what the tool
produced, and a step that failed reports it as failed.

## Composition

`ptc` is one of the sources the core's composition draws a step's capabilities from. It
is named in the composition alongside the tools themselves, so that a deployment which
does not offer tools to its model does not carry a provider for them either.

The composition decides the order of the sources. `ptc` does not assume it is the only one,
and does not reserve a name another source might use.

## The obligation it carries

The layer this belongs to is necessary: a complete agent has these capabilities. `ptc`
therefore ships with the harness rather than being installed by a deployment that wants
it, and it has no "disabled" configuration — a deployment that does not want to give its
model tools does not enable this component, it removes tools from the composition.
