# A language server, offered to the model as a tool

A language server understands one language: it can tell you what a symbol is, where it is
used, what is wrong with it, and how to fix it. `lsp` runs one and offers what it knows
to the model as tools — a model that is writing that language can ask it instead of
guessing.

The server is external. The harness runs it, talks to it in the protocol it speaks, and
presents what it answers; it does not implement the language.

## Scope

This document covers what the model can ask a language server, where the server comes
from, and what the answer is worth. It does not cover editing — that is the tools that
write files' — nor running the program, which is `files` and `terminal`'s.

## What the model gets

| Tool | Answers |
|:--|:--|
| `lsp_definition` | Where this symbol is defined |
| `lsp_references` | Where this symbol is used |
| `lsp_hover` | What this symbol is — its definition and docstring |
| `lsp_diagnostics` | What is wrong with this file |
| `lsp_rename_preview` | What renaming this symbol would change |

Each is a question with an answer, and the answer is what the server said.

**`lsp_rename_preview` answers, it does not write.** It reports the positions a rename
would touch; the file is not changed. A model that wants the change made makes it with the
tools that write files — `lsp` does not edit.

A tool that the server cannot answer reports that. A server that does not know the
language in hand says so; the harness does not present an answer it did not get as though
it were one.

## The server is a value in the composition

Which server runs, for which language, and how to start it are values the composition
carries. There is no configuration file the harness reads on startup: a deployment that
wants a server for a language names it where it names its tools, and a deployment that
wants none names none.

## It is a tool, not an oracle

The model asks the server; the server answers with what it knows. A server's answer is
not the truth about the program — it is what that server, with its understanding of that
language, concluded. The model is expected to weigh it the way it weighs anything else
it is told.

## What `lsp` does not do

It does not edit. A model that wants a change written makes it with the tools that write
files; the language server says what the change would be, and the model decides.

It does not run the program. Running code is `files` and `terminal`'s business; a server
tells you about the code, not about what it did when it ran.

## Composition

`lsp` is named in the composition alongside the tools it offers, so a deployment that does
not work in a language the harness has a server for does not carry one.

## The obligation it carries

The layer this belongs to is necessary: a complete agent can ask about the language it is
working in. `lsp` ships with the harness, and it has no "disabled" configuration — a
deployment that wants no server names none, rather than switching the component off.
