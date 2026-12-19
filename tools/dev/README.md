# Optional developer visualization tools

This installation is optional; the game and its CI do not depend on it.
Requires Python 3.12+, Git, Node.js 18+, and uv on PATH if Graphify is not installed.

From the repository root:

```sh
python tools/dev/install_visualization.py
```

The installer pins Graphify 0.9.130 and Archify 3.3.5 (exact Git commit).
Archify and its PR companion are installed in the project skill directories.
The installer preserves unmanaged skill directories and refuses incompatible
versions rather than overwriting them.

To index the Godot prototype locally (no semantic extraction required):

```sh
graphify update . --force --no-cluster
graphify explain player.gd --graph graphify-out/graph.json
node .agents/skills/archify/bin/archify.mjs doctor
```

Upstream Graphify's language coverage depends on the installed version.
The installer preserves an existing compatible installation, including any
locally installed language extensions. It does not install third-party extensions.

Generated graphs, diagrams, installation caches and downloaded skills are
not tracked. Do not include generated artifacts in public changesets.
