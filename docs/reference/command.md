# Named commands

A command is a named thing a session can invoke, whose text the model writes rather than
which it looks up. Invoking it runs what the name says, in the session, with the session's
identity — a command is a shortcut to writing, not a separate kind of thing.

The name a command answers to is what the caller gave it. There is no built-in set of
names and no reserved namespace: a deployment that wants to call something `run` may, and
the model that invokes it sees the same name it was told.

## Scope

This document covers what a command is, where its text comes from, and the authority it
runs with. It does not cover what a command does when it runs — that is the work's — nor
when it is invoked, which is the caller's.

## A command is text the model supplies

The command's content comes from the invocation, not from a file the harness loads. A
deployment that wants a command to be available names it where it names other tools; the
harness does not watch a directory for files to turn into commands.

## Invoking is not a privilege

A command carries no authority of its own. What it may do is what the session may do: the
tools it reaches, the files it can touch, the approvals it needs are the session's, and a
command cannot grant itself anything the session does not have.

Because it runs in the session, a command that needs approval gets it the way any other
work does — and a command run by a delegated caller is bound by the same rules a delegated
caller is bound by.

## What a command is not

It is not a workflow. A command does one thing when it is invoked; a sequence of steps is
`workflow`'s business.

It is not a schedule. When a command is invoked is the caller's business; when it should
run on its own is `schedule`'s.

It is not a preset. What a command does when it runs is not what a deployment is
configured as — `ptc` and the composition decide what a step may contain, and a command
does not change either.

## Composition

`command` is named in the composition alongside the tools a session can invoke, so a
deployment that gives its model no named commands does not carry it.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can be told to do something by
name. `command` ships with the harness, and it has no "disabled" configuration — a
deployment that gives its model no named commands names none, rather than switching the
component off.
