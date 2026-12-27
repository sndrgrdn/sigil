# Sigil documentation

Sigil is a native macOS launcher written in Blood (`0.0.23`) on `pkg/ui` (Metal). It searches installed applications, evaluates inline math and unit or currency conversions, browses emoji and symbols, runs macOS system actions, and opens web searches.

Each page below covers one purpose and links to related topics.

## Tutorials

Start here if you are building and running Sigil for the first time:

- [Get started with Sigil](tutorials/getting-started.md): build `Sigil.app`, summon the panel with `Cmd+Space`, run your first search, evaluate a conversion, and position the window.

## How-to guides

Follow these procedures to complete specific tasks:

- [Daily launcher workflows](how-to/daily-workflows.md): run exact calculations, refresh currency rates, paste emoji, pin or hide entries, use web argument pills, and snap the panel vertically.
- [Build, verify, and package Sigil](how-to/build-and-verify.md): run `blood check`, tests, lint, sanitizers, `otool-check`, PGO app bundling, headless screenshot previews, and golden diffs.

## Reference

Look up shortcuts, CLI flags, commands, tables, packages, and visual tokens:

- [Shortcuts, CLI flags, and paths](reference/cli-and-shortcuts.md): keyboard bindings, CLI flags, built-in commands, macOS system actions, web fallbacks, SQLite tables, and file paths.
- [Package architecture](architecture/overview.md): workspace packages, capability boundaries, native Objective-C bridge symbols, state machines, and verification checks.
- [Design system](../DESIGN.md): Carbon Glass dark and light palettes, concentric shapes, typography, spacing, and `pkg/ui` invariants.
- [Glossary](../GLOSSARY.md): canonical Sigil terminology and avoided synonyms.

## Explanation

Read these pages for the reasoning behind Sigil's design:

- [Design decisions](explanation/design-decisions.md): why Sigil separates a capability-free core from native edges, compiles defaults instead of reading config files, uses exact decimal and rational arithmetic, and renders with native macOS Popover glass.
- [Project overview](../README.md): feature summary, screenshots, requirements, and quick install.
- [Contributor guide](../AGENTS.md): repository rules, Blood `0.0.23` invariants, and verification gates.
- [Blood 0.0.23 playbook](blood-0.0.23-playbook.md): source-verified Blood language, `pkg/ui`, stdlib, sanitizer, and `pkg/verify` reference.
- [Blood upstream bug log](blood-upstream-bugs.md): verified compiler and `pkg/ui` defects encountered while building Sigil.
