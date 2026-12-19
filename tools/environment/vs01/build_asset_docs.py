"""Generate VS01 asset library documentation and sanitized provenance copies."""
from __future__ import annotations

import hashlib
import json
import re
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
GAMES_ROOT = REPO.parent.parent
ASSETS_ROOT = GAMES_ROOT / "Assets-Ostravon"
LIB = ASSETS_ROOT / "VS01"
RUNTIME = LIB / "runtime"
PROJECT = REPO / "prototypes" / "fps-sandbox"
DOCS = PROJECT / "docs"
PROV = PROJECT / "assets" / "environment" / "vs01" / "provenance"

REQUIRED_MODELS = ["fern_02", "rock_moss_set_01", "rock_face_02", "barrel_03"]
REQUIRED_TEXTURES = ["forest_leaves_02", "forest_leaves_04", "roots", "forest_floor",
                     "metal_plate_02", "rusty_painted_metal", "rusty_metal_03"]


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def mb(value: int | float) -> str:
    return f"{value / 1024 ** 2:.2f} Mo"


def authors(entry: dict) -> str:
    raw = entry.get("authors") or {}
    if isinstance(raw, dict):
        return ", ".join(f"{name}" for name in raw) or "Poly Haven"
    return str(raw)


def sanitize(value, replacements: list[tuple[str, str]]):
    if isinstance(value, str):
        for old, new in replacements:
            value = value.replace(old, new)
            value = value.replace(old.replace("\\", "/"), new)
        return value
    if isinstance(value, list):
        return [sanitize(item, replacements) for item in value]
    if isinstance(value, dict):
        return {key: sanitize(item, replacements) for key, item in value.items()}
    return value


def main() -> int:
    PROV.mkdir(parents=True, exist_ok=True)
    DOCS.mkdir(parents=True, exist_ok=True)
    poly = load(LIB / "polyhaven_manifest.json")
    pipeline = load(RUNTIME / "vs01_pipeline_manifest.json")
    kit = load(RUNTIME / "industrial" / "kit" / "industrial_kit_manifest.json")
    ruin = load(RUNTIME / "industrial" / "ruin" / "industrial_ruin_manifest.json")
    conifers = load(RUNTIME / "trees" / "conifers" / "conifers_manifest.json")
    replacements = [(str(LIB), "Assets-Ostravon/VS01"), (str(ASSETS_ROOT), "Assets-Ostravon"),
                    (str(GAMES_ROOT), "<workspace>/Jeux video"), (str(REPO), "<repo>")]
    for source_name in ["polyhaven_manifest.json"]:
        (PROV / source_name).write_text(json.dumps(sanitize(poly, replacements), indent=2, ensure_ascii=False), encoding="utf-8")
    (PROV / "vs01_pipeline_manifest.json").write_text(json.dumps(sanitize(pipeline, replacements), indent=2, ensure_ascii=False), encoding="utf-8")
    (PROV / "industrial_kit_manifest.json").write_text(json.dumps(sanitize(kit, replacements), indent=2, ensure_ascii=False), encoding="utf-8")
    (PROV / "industrial_ruin_manifest.json").write_text(json.dumps(sanitize(ruin, replacements), indent=2, ensure_ascii=False), encoding="utf-8")
    (PROV / "conifers_manifest.json").write_text(json.dumps(sanitize(conifers, replacements), indent=2, ensure_ascii=False), encoding="utf-8")

    # SHA-256 of every runtime asset shipped in the Godot repository.
    runtime_dir = PROJECT / "assets" / "environment" / "vs01"
    lines = []
    for path in sorted(p for p in runtime_dir.rglob("*") if p.is_file() and "provenance" not in p.parts):
        lines.append(f"{sha256_file(path)}  {path.relative_to(runtime_dir).as_posix()}")
    (PROV / "RUNTIME_SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    asset_sums = []
    for path in sorted(p for p in runtime_dir.rglob("*") if p.is_file() and "provenance" not in p.parts
                       and p.suffix != ".import"):
        asset_sums.append(f"{sha256_file(path)}  {path.relative_to(runtime_dir).as_posix()}")
    (PROV / "SHA256SUMS.txt").write_text("\n".join(asset_sums) + "\n", encoding="utf-8")

    by_id = {entry["id"]: entry for entry in poly["assets"]}
    meshes = pipeline["meshes"]
    meshes_by_pack: dict[str, list[dict]] = {}
    for mesh in meshes:
        # Pack name is inferred from the runtime GLB folder (barrel -> props/barrel/barrel.glb).
        glb = mesh["pack_glb"].replace("\\", "/")
        for pack_name in pipeline["packs"]:
            if glb.endswith(f"/{pack_name}/{pack_name}.glb"):
                meshes_by_pack.setdefault(pack_name, []).append(mesh)
                break

    conifer_by_mesh = {item["mesh"]: item for item in conifers["meshes"]}
    out: list[str] = []
    add = out.append
    add("# Ostravon VS01 — Bibliothèque de ressources naturelles et industrielles")
    add("")
    add(f"> Généré le {time.strftime('%Y-%m-%d')} depuis les manifestes de provenance. "
        "Toutes les ressources Poly Haven sont sous **CC0 1.0 Universal** (domaine public) ; "
        "aucun contenu de licence incertain n'est intégré. Les fichiers sources lourds restent "
        "hors du dépôt Godot, sous `Assets-Ostravon/VS01/sources/` ; seules les versions "
        "optimisées sont versionnées dans `prototypes/fps-sandbox/assets/environment/vs01/`.")
    add("")
    add("## Synthèse")
    add("")
    total_sources = poly["total_bytes"]
    runtime_files = [p for p in RUNTIME.rglob("*") if p.is_file() and "materials" not in p.relative_to(RUNTIME).parts]
    total_runtime = sum(p.stat().st_size for p in runtime_files)
    add(f"- Téléchargement Poly Haven total : **{mb(total_sources)}** (budget initial 5 Go, largement respecté), 2K uniquement.")
    add(f"- Bibliothèque runtime (GLB, aperçus, manifestes) : **{mb(total_runtime)}** ; "
        f"{len(pipeline['packs'])} packs de modèles nature, {len(kit['pieces'])} pièces de kit industriel original, "
        "1 station assemblée, 1 pack de conifères en cartes alpha.")
    add(f"- Copies runtime 1K des matériaux du kit : `Assets-Ostravon/VS01/runtime/materials/` ; "
        "les sources 2K restent dans `sources/polyhaven/textures/`.")
    add("- Textures de terrain 2K copiées dans le dépôt : `assets/environment/vs01/terrain/` (forêt, terre humide, roche lichénée).")
    add("- Ciel : HDRI Poly Haven `misty_pines` 2K (`assets/environment/vs01/sky/misty_pines_2k.hdr`).")
    add("")
    add("## Modèles Poly Haven requis")
    add("")
    for asset_id in REQUIRED_MODELS:
        entry = by_id[asset_id]
        source_dir = LIB / "sources" / "polyhaven" / "models" / asset_id
        gltf = next(source_dir.glob("*.gltf"))
        add(f"### `{asset_id}` — {entry.get('name', asset_id)}")
        add("")
        add(f"- **URL** : {entry['url']} — **Auteur** : {authors(entry)} — **Licence** : CC0 1.0")
        add(f"- **Source 2K** : {mb(entry['bytes'])} ; SHA-256 du glTF source `{sha256_file(gltf)}`.")
        add("")
        add("| Maillage optimisé | Triangles (source → runtime) | Dimensions Blender X×Y×Z (m) | Matériaux | Collision |")
        add("| --- | ---: | --- | --- | --- |")
        for pack_name, pack_meshes in meshes_by_pack.items():
            for mesh in pack_meshes:
                if mesh["source"] != asset_id:
                    continue
                dims = " × ".join(f"{v:.2f}" for v in mesh["dimensions_blender_xyz_m"])
                collision = "boîte simplifiée" if mesh.get("collision_box_m") else "aucune"
                add(f"| `{mesh['mesh']}` | {mesh['source_triangles']:,} → {mesh['triangles']:,} | {dims} | "
                    f"{', '.join(mesh['materials'])} | {collision} |")
        add("")
        pack_names = sorted({m["pack_glb"].replace('\\', '/').split('/')[-1] for m in meshes if m["source"] == asset_id})
        for pack_glb in pack_names:
            matches = [m for m in meshes if m["pack_glb"].replace('\\', '/').endswith("/" + pack_glb)]
            if matches:
                add(f"- **Runtime** : `{pack_glb}` — {mb(matches[0]['pack_glb_bytes'])} — SHA-256 `{matches[0]['pack_glb_sha256']}`.")
        add("")

    add("## Modèles CC0 complémentaires")
    add("")
    add("| Asset | Auteur | URL | Licence | Source 2K | Sorties runtime | Triangles runtime | Matériaux | Poids runtime |")
    add("| --- | --- | --- | --- | ---: | --- | ---: | --- | ---: |")
    extra_models = ["fir_tree_01", "fir_sapling_medium", "tree_small_02", "grass_medium_01", "shrub_01",
                    "nettle_plant", "moss_01", "dead_tree_trunk", "dead_tree_trunk_02", "dry_branches_medium_01",
                    "rock_07", "rock_09", "boulder_01", "modular_industrial_pipes_01"]
    for asset_id in extra_models:
        entry = by_id[asset_id]
        outputs = [m for m in meshes if m["source"] == asset_id]
        if asset_id == "fir_tree_01":
            outputs_text = "`conifers.glb` : " + ", ".join(f"`{c['mesh']}` ({c['triangles']})" for c in conifers["meshes"])
            tris = str(sum(c["triangles"] for c in conifers["meshes"]))
            mats = "M_VS01_FirBark, M_VS01_FirNeedles"
            weight = mb(conifers["glb_bytes"])
            runtime_note = " + cartes alpha `fir_cards_rgba.png`"
        else:
            outputs_text = ", ".join(f"`{m['mesh']}`" for m in outputs) or "—"
            tris = str(sum(m["triangles"] for m in outputs))
            mats = ", ".join(sorted({mat for m in outputs for mat in m["materials"]})) or "—"
            weight = mb(sum({m["pack_glb_bytes"] for m in outputs}))
            runtime_note = ""
        add(f"| `{asset_id}` | {authors(entry)} | {entry['url']} | CC0 1.0 | {mb(entry['bytes'])} | {outputs_text} | {tris} | {mats} | {weight}{runtime_note} |")
    add("")
    add("Le conifère `fir_tree_01` source compte 0,5 à 4,2 M de triangles par variante ; sa décimation naïve "
        "détruisait les aiguilles. Le pipeline a donc isolé quatre rameaux de son atlas de branches (CC0) en cartes "
        "alpha (matte par contraste local), puis construit des conifères à tronc effilé et étages de cartes "
        "retombantes. Détails : `vs01/provenance/conifers_manifest.json` et `tools/environment/vs01/build_card_conifers.py`.")
    add("")

    add("## Textures Poly Haven")
    add("")
    add("| Asset | Rôle | Auteur | URL | Licence | Résolution | Cartes 2K | Poids source | SHA-256 carte diffuse |")
    add("| --- | --- | --- | --- | --- | --- | --- | ---: | --- |")
    usage = {
        "forest_leaves_02": "Sol forestier principal (Terrain3D, 2K)",
        "forest_leaves_04": "Réserve bibliothèque (litière sèche)",
        "roots": "Réserve bibliothèque (racines, terre humide)",
        "forest_floor": "Réserve bibliothèque (litière + gravier)",
        "metal_plate_02": "Kit industriel — matériau galvanisé 1K runtime",
        "rusty_painted_metal": "Kit industriel — bardage peint rouillé 1K runtime",
        "rusty_metal_03": "Kit industriel — acier rouillé, IPN, tuyaux 1K runtime",
        "brown_mud_leaves_01": "Réserve / variation terre humide",
        "forest_ground_05": "Réserve bibliothèque (sol forestier nu)",
        "gravel_floor": "Réserve bibliothèque (gravier) ; copie 1K kit",
        "concrete_floor_worn_001": "Kit industriel — béton vieilli 1K runtime",
        "corrugated_iron": "Kit industriel — bardage et toiture ondulés 1K runtime",
        "metal_plate": "Kit industriel — plaques sombres 1K runtime",
        "mud_forest": "Terre humide du sentier étroit et de la clairière (Terrain3D, 2K)",
        "mossy_rock": "Roche lichénée des pentes et affleurements (Terrain3D, 2K)",
        "rocky_trail_02": "Réserve bibliothèque (terre caillouteuse)",
    }
    required_texture_set = set(REQUIRED_TEXTURES)
    for asset_id in REQUIRED_TEXTURES + [k for k in usage if k not in required_texture_set]:
        entry = by_id[asset_id]
        maps = entry.get("maps", {})
        diff_file = maps.get("diffuse", {}).get("file", "—")
        diff_path = LIB / "sources" / "polyhaven" / "textures" / asset_id / diff_file if diff_file != "—" else None
        diff_sha = sha256_file(diff_path) if diff_path and diff_path.exists() else "—"
        add(f"| `{asset_id}` | {usage[asset_id]} | {authors(entry)} | {entry['url']} | CC0 1.0 | 2048 × 2048 | "
            f"{', '.join(maps)} | {mb(entry['bytes'])} | `{diff_sha}` |")
    add("")
    add("Chaque entrée `sources/polyhaven/textures/<id>/` contient les cartes 2K originales (diffuse, normale GL, "
        "ARM — AO/Rugosimétrie/Métal — et déplacement) ; les SHA-256 de tous les fichiers sont dans "
        "`vs01/provenance/polyhaven_manifest.json`. Les copies runtime 1K du kit sont dans "
        "`runtime/materials/<id>/` (poids et SHA-256 dans `RUNTIME_SHA256SUMS.txt`).")
    add("")

    add("## HDRI")
    add("")
    add("| Asset | Rôle | Auteur | URL | Licence | Résolution | Poids | SHA-256 |")
    add("| --- | --- | --- | --- | --- | --- | ---: | --- |")
    for asset_id, role in [("misty_pines", "Ciel du First Playable V0.5.1 (PanoramaSkyMaterial)"),
                           ("mossy_forest", "Alternative bibliothèque")]:
        entry = by_id[asset_id]
        hdr = LIB / "sources" / "polyhaven" / "hdris" / asset_id / entry["entry_file"]
        add(f"| `{asset_id}` | {role} | {authors(entry)} | {entry['url']} | CC0 1.0 | 2048 × 1024 HDR | "
            f"{mb(entry['bytes'])} | `{sha256_file(hdr)}` |")
    add("")

    add("## Kit industriel original (géométrie Ostravon, textures CC0)")
    add("")
    add(f"`industrial_kit.glb` — {mb(kit['glb_bytes'])} — SHA-256 `{kit['glb_sha256']}` — {kit['piece_count']} pièces. "
        "Origines et dimensions en mètres ; collisions : `industrial_kit_collision.glb`.")
    add("")
    add("| Pièce | Rôle | Dimensions (m) | Triangles | Matériaux | Collision (m) |")
    add("| --- | --- | --- | ---: | --- | --- |")
    for piece in kit["pieces"]:
        dims = " × ".join(f"{v:.2f}" for v in piece["dimensions_blender_xyz_m"])
        col = " × ".join(f"{v:.2f}" for v in piece["collision_box_m"])
        add(f"| `{piece['name']}` — {piece['label']} | {piece['role']} | {dims} | {piece['triangles']:,} | "
            f"{', '.join(piece['materials'])} | {col} |")
    add("")

    add("## Infrastructure assemblée — Station 07")
    add("")
    add(f"`industrial_ruin.glb` — **{ruin['triangles']:,} triangles**, {mb(ruin['glb_bytes'])}, SHA-256 `{ruin['glb_sha256']}`. "
        f"Emprise {ruin['footprint_m'][0]:.0f} × {ruin['footprint_m'][1]:.0f} m, hauteur {ruin['height_m']} m, "
        f"{len(ruin['collision_boxes'])} boîtes de collision. Aperçu : `vs01/provenance` et `runtime/industrial/ruin/preview.png`.")
    add("")
    add("| Groupe de maillage | Triangles | Matériaux |")
    add("| --- | ---: | --- |")
    for item in ruin["meshes"]:
        add(f"| `{item['name']}` | {item['triangles']:,} | {', '.join(item['materials'])} |")
    add("")

    add("## Conifères en cartes alpha")
    add("")
    add(f"`conifers.glb` — {mb(conifers['glb_bytes'])} — SHA-256 `{conifers['glb_sha256']}` ; atlas `fir_cards_rgba.png` "
        f"SHA-256 `{conifers['card_atlas_sha256']}`.")
    add("")
    add("| Maillage | LOD | Triangles | Hauteur (m) | Étages | Cartes/étage |")
    add("| --- | ---: | ---: | ---: | ---: | ---: |")
    for item in conifers["meshes"]:
        add(f"| `{item['mesh']}` | {item['lod']} | {item['triangles']} | {item['height_m']} | {item['whorls']} | {item['cards_per_whorl']} |")
    add("")

    add("## Ressources Erwan / E0.1–E0.2 explorées")
    add("")
    add("Les travaux `Ostravon-env-e01` (E0.1 et E0.2) ont été inventoriés avant téléchargement : "
        "modèles Poly Haven 1K (`fern_02`, `grass_medium_01`, `rock_07`, `rock_09`, `boulder_01`, "
        "`modular_industrial_pipes_01`, `barrel_01`, `street_lamp_01`, etc.), HDRI `industrial_sunset_02`, "
        "textures ambientCG (asphalte, béton, gravier, métal, métal rouillé, acier peint, acier ondulé) et "
        "bibliothèque PBR E0.1. Aucun fichier n'a été copié sans vérification : les ressources finales ont été "
        "retéléchargées en 2K depuis Poly Haven avec manifeste et SHA-256, et le kit/la station ont été "
        "réécrits originalement dans Blender en s'inspirant du vocabulaire industriel E0.2 (bardage ondulé, "
        "acier peint/rouillé, passerelle, caillebotis, garde-corps, boîtier électrique, câbles).")
    add("")
    add("## Fichiers de provenance")
    add("")
    add("- `assets/environment/vs01/provenance/polyhaven_manifest.json` : URLs, auteurs, licences, SHA-256 de tous les fichiers sources.")
    add("- `.../vs01_pipeline_manifest.json` : triangles, dimensions, matériaux, collisions, SHA-256 des packs.")
    add("- `.../industrial_kit_manifest.json`, `.../industrial_ruin_manifest.json`, `.../conifers_manifest.json`.")
    add("- `.../RUNTIME_SHA256SUMS.txt` : empreintes de tous les fichiers runtime embarqués dans le dépôt.")
    add("- `.../SHA256SUMS.txt` : empreintes des fichiers d'assets du dossier `vs01/`.")
    (DOCS / "VS01_ASSET_LIBRARY.md").write_text("\n".join(out) + "\n", encoding="utf-8")
    print("DOCS_OK", DOCS / "VS01_ASSET_LIBRARY.md", "runtime_mb=", round(total_runtime / 1024 ** 2, 2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
