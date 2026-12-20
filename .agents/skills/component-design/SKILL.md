---
name: component-design
description: Apply the owner's component design preference when building or restructuring software, game levels, reusable features, editable data or asset pipelines. Use for design, implementation and architecture reviews where component boundaries matter.
---

# Component design

Preserve the owner's ability to edit the product alongside other developers and agents. Prefer self-contained components with narrow, explicit contracts. Use the host platform's existing conventions.

## Make ownership deliberate

- Identify who owns each value, object lifetime and decision. Keep the composition root responsible for wiring. Keep domain rules, presentation, persistence and input independently replaceable.
- Prefer composition over deep inheritance. Pass required collaborators through typed references, narrow interfaces or signals. Avoid global registries, internal paths through sibling trees, and components that silently construct replacements for missing dependencies.
- Keep author-controlled layout, references, balance and art in the editor or data files. Read saved transforms and material settings as the starting state. Apply transient effects relative to that state and restore it. Make automatic layout explicit.
- Store reusable definitions in a queryable, validated catalogue where useful. Use stable identifiers and one authoritative source for each setting. Give consumers only the slice they need. Keep live state separate from shared definitions.
- Preserve existing authored work and compatibility at public boundaries. Make changes incrementally. Follow the project's existing approval and access rules.

## Check the workflow

Prove a representative edit survives save, reload, launch and reset. Swap a component or asset without editing its consumer. Check that a second instance remains unchanged, missing bindings produce useful diagnostics, and removing an optional part is safe. Document where a human makes the next edit and which files can be changed independently.

Refine this guidance when the owner establishes a new preference. Keep project-specific tuning and paths in that project's documentation.
