"""Enable the bundled MCP for Blender addon inside the isolated profile only."""
import bpy

bpy.ops.preferences.addon_enable(module="addon")
print("OST_ADDON_ENABLED", any(a.module == "addon" for a in bpy.context.preferences.addons))
bpy.ops.wm.save_userpref()
