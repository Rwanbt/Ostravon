# Character Lab unifié — correction de l'aperçu

User requested one character creation workflow instead of two redundant menu entries, and automatic preview updates.

## Navigation and profile ownership

Main menu exposes exactly one "Character Lab" button. Workshop opens Creation by default (index4; stable specialist indices0–3), with tabs Creation, Identité avancée, Groom Studio, Animation Lab, Avatar animé. Shared save/load/import and playable test controls, no separate back/title/save/test controls inside the embedded creator. The existing creator component scene remains available internally for isolated tests; no separate main-menu entry. Legacy specialist scenes/tools remain. Valid profile slot loads automatically on entry; invalid saved file is not overwritten automatically. Test-game return always uses the unified workshop. Inactive workspaces suspend processing/viewport drawing; creator cancels pending staging work on suspension and resumes latest draft when selected.

Creation owns a detached draft while active. Workshop collects it before navigation or save, retaining advanced curves and material settings. Advanced anatomy and legacy-only hair edits sync back to creation; pigment-only edits update existing Groom Studio even when anatomy is unchanged. If advanced groom is explicitly discarded/replaced, the old groom editor is invalidated and cannot resurrect the old document. Opening Groom Studio with no advanced document still initializes its existing starting groom. Existing advanced identity remains the detailed legacy editor, not a second production save slot. Animation and avatar contracts unchanged.

## Automatic preview

Before, the creator changed the profile draft but required the explicit Apply button. Now controlled slider, skin, hair color and preset edits schedule an automatic refresh after 150ms of monotonic idle time. Latest draft wins; at most one staging avatar, previous valid avatar visible until successful publication. Outdated async results are discarded; no stale overwrite. Save/test gated by exact in-memory current preview; UI uses cheap revision readiness. Retry button only shown after failure. The hair-pigment settings previously used a StringName key via dictionary dot assignment, incompatible with strict profile normalization; explicit String key and checked normalization fix actual shader pigment changes. Preview camera face framing adjusted for embedded height. No new gameplay defaults.

Debounce is NOT a guarantee of 150ms full reconstruction: existing anatomy initialization/legacy path and main-thread GPU upload can still stall. Advanced background preparation is bounded and coalesced, but suspended job cancellation can wait for current cooperative stage. This is automatic replacement, not continuous per-frame morphing while dragging. Exact snapshot comparison remains before save. Serialization checks compare numeric values within 1e-12 because the JSON parser may change a last binary digit; all structure and strings exact.

## Tests

Final targeted CPU: unified29, component31, navigation25, profile workshop95, playable28, settings189, async source27 =424. Actual RTX3060 Forward+ component32 and final unified31 =63. Exported Linux PCK (159 MiB), outside project, unified29, no script errors. Total 516 assertions; repeated earlier iterations excluded. Import clean. GPU capture compares initial and updated actual preview, same camera, height .00→.30, skin and hair colors; component asserts actual blend weight and pigment, latest-wins behavior. Unified tests cover menu uniqueness, profile auto-load, sync both ways, material-only edit, cancel pending on navigation, explicit classic replacement, no stale groom editor, save and playable roundtrip. Dedicated server menu gate unchanged. Native Windows execution not tested.

[Unified UI](groom-review/character-unified-workshop.jpg) · [Real before/after](groom-review/character-unified-live-preview.jpg). The sparse hair in the screenshot is a synthetic fixture, not a final hairstyle.

Previous P1 checkpoint separately committed as 1696e1b; see [crown and edge](GROOM_STUDIO_P1_CROWN_EDGE.md). No merge.

## Couleur des yeux dans Création

Deux iris synchronisés par défaut lorsque leurs couleurs sont identiques, ou indépendants (hétérochromie). Utilise FaceStyle existant sans migration du profil. Les changements isolés modifient immédiatement les matériaux du personnage résident, sans reconstruction du corps ou des cheveux ; en cas de préparation en cours, la dernière couleur suit le brouillon. Relier les yeux reprend la couleur gauche. Tests CPU : creator 39, unified 33, profile workshop 95, zéro échec. Pas de nouvelle capture GPU ni de redémarrage de la session utilisateur.
