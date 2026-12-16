# Named commands

A command is a named shortcut a person invokes in a session. It is a name and what it
does; invoking it does that, in the session, without the session's model being asked.

A command is not a prompt. The text it stands for is a deployment's value, registered
where the other values are — not something the model writes at the moment of use.

The name a command answers to is what the deployment gave it. There is no built-in set
of names and no reserved namespace: a deployment that wants to call something `run` may.

## Scope

This document covers what a command is, where it comes from, and the authority it runs
with. It does not cover what a command does when it runs — that is the work's — nor when
it is invoked, which is the caller's.

## A command is registered, not looked up in a directory

A command's definition is a value in the composition: a name, and what invoking it does.
The harness does not watch a directory for files to turn into commands, and does not read
a configuration file for them at startup.

The invocation reaches the command by the name the caller gave; what the command does is
what the deployment registered under that name, unchanged by the caller.

## Invoking is not a privilege

A command carries no authority of its own. What it may do is what the session may do: the
tools it reaches, the files it can touch, the approvals it needs are the session's, and a
command cannot grant itself anything the session does not have.

Because it runs in the session, a command that needs approval gets it the way any other
work does.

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
deployment that gives its session no named commands does not carry it.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can be told to do something by
name. `command` ships with the harness, and it has no "disabled" configuration — a
deployment that gives its session no named commands names none, rather than switching the
component off.
