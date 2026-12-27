# CS Memories tests

- `audits/` contains headless gameplay and asset validation scripts. Run Godot audits with `godot --headless --path . --script res://tests/audits/<audit>.gd`.
- `visual/` contains render captures and isolated visual experiments; run with the renderer and display setup specified by the corresponding GitHub Actions workflow.
- CI workflows are the authoritative list of automated checks. Keep test scripts independent from runtime code and never preload test code from gameplay scenes.

The core workflow also runs `audit_runtime_dependency_graph.py`, which rejects static GDScript preload cycles, dangling scene script references and runtime dependencies on test/tool folders.
