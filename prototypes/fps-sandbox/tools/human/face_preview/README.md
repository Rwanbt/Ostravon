# Facial expression preview

From the FPS sandbox, after a Godot editor import, run in a virtual Wayland session:

```sh
godot --audio-driver Dummy --display-driver wayland --rendering-method forward_plus --disable-vsync --path . --script tools/human/face_preview/preview.gd -- /tmp/opencode/ostravon-face
```

The argument is the output directory. The preview renders the neutral face, blink and reopening across three morphologies. It uses the existing foundation GLB and does not change the character lab.

The binary fixtures are tied to the vertex order of `human_foundation.glb` (SHA-256 `fc95638180aeb6d92ea6c6c847373f3e12a480c6754f1a4507e9dd613d231fb7`). Displacement and normal textures are little-endian RGBA float32, 256 × 64; brow bindings contain three vertex indices, three barycentric weights, a depth offset, pigment and opacity per ribbon vertex.

The blink displacement uses Mika Suominen's MakeHuman Community [FaceUnits 01](https://static.makehumancommunity.org/assets/assetpacks/faceunits01.html) targets (CC0), fitted to the foundation and its eyelash proxy. The brow, lip, eye motion and corneal algorithms reuse portions of Humanoit at `b802c2a8429c640fa871c23e3491e76a5778f9f4`; see LICENSE-Humanoit. No external runtime dependencies are needed beyond Godot and the sandbox assets.
