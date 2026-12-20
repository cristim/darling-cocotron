# Working on cocotron

**[AGENTS.md](AGENTS.md) is the source of truth.** It carries the two rules checked in every
review: the clean-room boundary (no disassembly, no decompilation, no reading machine code)
and the commit standard. Read it before changing anything here.

Darling's fork of the Cocotron: AppKit, CoreGraphics, CoreText, QuartzCore, CoreData and Onyx2D.
This is where almost all of Darling's GUI work happens.

Layout, build and test commands, and the traps are in AGENTS.md section 3. This repository
is built only through the superproject; there is no standalone build or test command.

The global guidance in `~/src/.claude/CLAUDE.md` and `~/.claude/CLAUDE.md` also applies, and
this repository's own rules take precedence where they conflict.
