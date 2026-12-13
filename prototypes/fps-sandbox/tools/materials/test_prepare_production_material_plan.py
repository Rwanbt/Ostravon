"""Focused read-only production mapping tests."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_production_material_plan as p


class ProductionPlanTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)

    def test_duplicate_catalog_rejected(self):
        row={"id":"a","label":"A","family":"organic","surface":"fabric",
             "tile_meters":1.0,"pattern":"organic","visual_kind":"pending"}
        path=self.root/"catalog.json"
        path.write_text(json.dumps({"schema_version":2,"materials":[row]}))
        rows,digest=p.load_catalog(path)
        self.assertEqual(rows["a"],row)
        self.assertEqual(digest,p.sha(path))
        path.write_text(json.dumps({"schema_version":2,"materials":[row,row]}))
        with self.assertRaises(ValueError):
            p.load_catalog(path)

    def test_symlink_and_missing_file(self):
        self.assertIsNone(p.file_record(self.root/"missing"))
        src=self.root/"file"
        src.write_bytes(b"fixture")
        link=self.root/"link"
        link.symlink_to(src)
        with self.assertRaises(ValueError):
            p.file_record(link)

    def test_rebased_resource_paths(self):
        row={"id":"brick_red","tile_meters":[1.6,1.6],"relief_m":.012,"pattern":"structured"}
        text=p.production_material(row).decode()
        self.assertIn("res://assets/materials/library/brick_red/albedo.png",text)
        self.assertNotIn("runtime_candidates",text)

    def test_missing_id_and_pending_collision(self):
        project=self.root/"project"
        runtime=self.root/"runtime"
        library=project/p.DEST
        library.mkdir(parents=True)
        rows=[]
        catalog={}
        for i in range(18):
            mid=f"fixture_{i}"
            folder=runtime/p.LIBRARY/mid
            folder.mkdir(parents=True)
            maps={}
            for key in p.MAPS:
                path=folder/key
                path.write_bytes(b"fixture")
                maps[key]={"path":"res://"+path.relative_to(runtime).as_posix(),
                           "sha256":p.sha(path)}
            rows.append({"id":mid,"revision":"fixture","manifest_sha256":"0"*64,
                         "source_sha256":"1"*64,"tile_meters":[1,1],"relief_m":.01,
                         "pattern":"organic","material_path":"res://"+p.LIBRARY+"/"+mid+"/material.tres",
                         "maps":maps})
            if i:
                catalog[mid]={"id":mid,"visual_kind":"pending","tile_meters":1,"pattern":"organic"}
        dest=library/"fixture_1"
        dest.mkdir()
        marker=dest/"material.tres"
        marker.write_bytes(b"existing")
        with patch.object(p,"production_material",return_value=b"proposal"):
            result=p.map_plan(project,runtime,rows,catalog)
        self.assertEqual(result["missing_catalog_ids"],["fixture_0"])
        self.assertEqual(result["existing_material_path_collisions"],["fixture_1"])
        self.assertTrue(any(x["id"]=="fixture_1" for x in result["conflicts"]))
        self.assertEqual(marker.read_bytes(),b"existing")
        self.assertTrue(all(x["effective_action"]=="review_only" for x in result["materials"]))

    def test_plan_never_promotes(self):
        data={"materials":[]}
        status={"selection_sha256":p.readiness.SELECTION_SHA,"technical_review_pass":True,
                "gates":{"rights":{"status":"blocked"},"physical_rtx4070":{"status":"missing"}}}
        with patch.object(p,"load_catalog",return_value=({},"0"*64)), \
             patch.object(p,"library_inventory",return_value=(data,{})), \
             patch.object(p.readiness,"selection",return_value=data), \
             patch.object(p.readiness,"identities",return_value=[]), \
             patch.object(p,"map_plan",return_value={}), \
             patch.object(p.readiness,"assess",return_value=status):
            result=p.plan(**{k:self.root for k in ("project","runtime","review","evidence_dir",
                                                  "root","quarantine","archive")})
            self.assertFalse(result["promotion_ready"])
            self.assertFalse(result["publication_ready"])
            self.assertFalse(result["writes_performed"])
            self.assertEqual(result["next_actions"][0]["current"]["status"],"blocked")


if __name__=="__main__":
    unittest.main()
