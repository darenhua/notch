# prototype-spec

This folder holds the plan for **Spec jigsaw**, a system that is not built yet. It will turn a prototype and the conversations around it into a hierarchical spec. Notch, this repository, is its first real input: we build Spec jigsaw, then use it to break the whole Notch project down into a spec tree.

| File | What it is |
|---|---|
| [`spec-jigsaw-specification.md`](spec-jigsaw-specification.md) | The full specification of the system to be built: data model, pour, flip, trays, gates, graphs, decision inbox, board, host interfaces and build plan |
| [`implementation-plan.md`](implementation-plan.md) | The implementation plan: a thin vertical slice of that spec, aimed at Notch (Cue, SwiftUI). It covers the UI spec model, how the tree is built from Notch, the PR amendment flow, the Claude Code mod architecture, build order and spikes |

Read the specification first, then the plan. The plan names the clauses of the spec that it uses, cuts down or leaves out (plan §3.2).

Both files are Markdown copies of Claude Docs, saved on 2026-12-18. The live docs may change after that:

- Implementation plan: https://claude.ai/artifact/M3L19KRsgSZvZmsq1tZsfD
- Specification: https://claude.ai/artifact/KXz3dQvoqPezdia8TAApH3
