# MCP clients, servers and resources

MCP is how this harness reaches tools and resources that live somewhere else. The client
connects to a server, discovers what it offers, and presents what it offers as tools the
model can call and resources it can read — through the same registry the model's other
tools come from.

The transport carries the MCP protocol; it does not decide what a server may offer. A
server that offers a tool offers it; a client that connects to it makes that tool
available by the name the server gave it.

## Scope

This document covers a connection as a value, how a server's tools enter the registry, and
what happens when a server disappears. It does not cover what a server may offer — the
transport decides that — nor whether a tool should be offered, which is the composition's.

## A connection is a value in the composition

Where a server is, how to reach it, and what to ask it for are values the composition
carries. There is no configuration file the harness reads on startup and no directory it
scans for servers: a deployment that wants a server names it where it names everything
else, and a deployment that wants none names none.

## A server's tools enter the registry like any other

A tool a server offers is registered under the name the server gave it, with the
declaration the server gave it. It reaches the model by the same path as a tool the
harness ships: the model sees one registry, not one list per source, and there is no
second place a server's tools could appear.

If a server offers a name that is already registered, the registry's rule applies — the
conflict is reported, it does not silently take the name.

## Resources are read, not called

A resource is something the model can read. Reading one is not a tool call and does not
go through the tool registry: it is a request for what a resource contains, answered with
that content, and it is recorded in the session the way a tool result is.

## A server that disappears

A server that stops responding leaves the tools it registered behind only for as long as
the connection holds. Once it is gone, its tools are unregistered and the model's next
attempt to call one reports that the tool is not registered — the model is not told a
tool exists that cannot be reached.

## What a client does not do

It does not interpret what a server offers. It presents what the server sent, under the
name the server sent it under, with the declaration the server sent. A client does not
decide that a server's tool is too dangerous, too slow, or not worth the model's
attention — that is a composition decision, made where the other tools are decided.

## Composition

`mcp` is named in the composition alongside the tools it brings, so a deployment that
talks to nothing else does not carry a client.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can reach what lives elsewhere.
`mcp` ships with the harness, and it has no "disabled" configuration — a deployment that
talks to no external server does not switch it off, it names no server.
