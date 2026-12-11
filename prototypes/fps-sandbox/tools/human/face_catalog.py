"""Canonical authoring catalog; generates the runtime catalog with the GLB."""

import json


MACROS = ("gender", "weight", "muscle", "height", "proportions")
V1 = MACROS + ("nose_width", "nose_depth", "mouth_width", "chin_width", "head_width",
               "shoulders", "neck_width")


def build_catalog(include_asymmetry=True):
    rows = []

    def add(key, group, label, directory="", stem="", ends=("decr", "incr"), side=""):
        paths = [f"{directory}/{stem}-{end}" if end else "" for end in ends] if directory else []
        rows.append({"id": key, "group": group, "label": label, "paths": paths,
                     "one_sided": bool(paths and not paths[0]), "side": side})

    for key, label in zip(MACROS, ("Feminine / masculine shape", "Body mass", "Muscle", "Height", "Body proportions")):
        add(key, "Body", label)
    add("shoulders", "Body", "Shoulder width", "torso", "measure-shoulder-dist")
    add("neck_width", "Body", "Neck width", "neck", "neck-scale-horiz")

    def pairs(group, directory, entries, prefix="", side=""):
        for key, label, stem, *ends in entries:
            add(prefix + key, group, label, directory, prefix + stem,
                ends[0] if ends else ("decr", "incr"), side)

    pairs("Head", "head", [
        ("head_width", "Head width", "head-scale-horiz"),
        ("head_height", "Head height", "head-scale-vert"),
        ("head_depth", "Head depth", "head-scale-depth"),
        ("skull_back", "Back of skull", "head-back-scale-depth"),
        ("face_age", "Apparent facial age", "head-age"),
        ("face_fat", "Facial fullness", "head-fat"),
        ("head_angle", "Head angle", "head-angle", ("in", "out")),
    ])
    for shape in ("diamond", "invertedtriangular", "oval", "rectangular", "round", "square", "triangular"):
        add("head_shape_" + shape, "Head", shape.replace("invertedtriangular", "Inverted triangle").capitalize(),
            "head", "head", ("", shape))
    pairs("Forehead & brows", "forehead", [
        ("forehead_height", "Forehead height", "forehead-scale-vert"),
        ("forehead_depth", "Forehead projection", "forehead-trans", ("backward", "forward")),
        ("temple_width", "Temple width", "forehead-temple"),
        ("forehead_shape", "Forehead contour", "forehead-nubian"),
    ])
    pairs("Forehead & brows", "eyebrows", [
        ("brow_angle", "Brow angle", "eyebrows-angle", ("down", "up")),
        ("brow_height", "Brow height", "eyebrows-trans", ("down", "up")),
        ("brow_depth", "Brow depth", "eyebrows-trans", ("backward", "forward")),
    ])
    pairs("Nose", "nose", [
        ("nose_width", "Nose width", "nose-scale-horiz"),
        ("nose_depth", "Nose depth", "nose-scale-depth"),
        ("nose_height", "Nose length", "nose-scale-vert"),
        ("nose_position", "Vertical position", "nose-trans", ("down", "up")),
        ("nose_projection", "Projection", "nose-trans", ("backward", "forward")),
        ("nose_base", "Base height", "nose-base", ("down", "up")),
        ("nose_compression", "Bridge compression", "nose-compression", ("compress", "uncompress")),
        ("nose_curve", "Bridge curvature", "nose-curve", ("concave", "convex")),
        ("nose_flare", "Nasal flare", "nose-flaring"),
        ("nose_bridge", "Bridge profile", "nose-greek"),
        ("nose_hump", "Bridge hump", "nose-hump"),
        ("nostril_angle", "Nostril angle", "nose-nostrils-angle", ("down", "up")),
        ("nostril_width", "Nostril width", "nose-nostrils-width"),
        ("nose_tip_angle", "Tip angle", "nose-point", ("down", "up")),
        ("nose_tip_width", "Tip width", "nose-point-width"),
        ("nose_septum", "Septum angle", "nose-septumangle"),
        ("nose_volume", "Nose volume", "nose-volume"),
        ("nose_upper_width", "Upper bridge width", "nose-width1"),
        ("nose_middle_width", "Middle bridge width", "nose-width2"),
        ("nose_lower_width", "Lower bridge width", "nose-width3"),
    ])
    pairs("Mouth", "mouth", [
        ("mouth_width", "Mouth width", "mouth-scale-horiz"),
        ("mouth_height", "Mouth height", "mouth-scale-vert"),
        ("mouth_depth", "Mouth depth", "mouth-scale-depth"),
        ("mouth_position", "Vertical position", "mouth-trans", ("down", "up")),
        ("mouth_projection", "Projection", "mouth-trans", ("backward", "forward")),
        ("mouth_corners", "Corner angle", "mouth-angles", ("down", "up")),
        ("cupids_bow", "Cupid's bow", "mouth-cupidsbow"),
        ("cupids_width", "Cupid's bow width", "mouth-cupidsbow-width"),
        ("dimples", "Dimples", "mouth-dimples", ("out", "in")),
        ("laugh_lines", "Smile lines", "mouth-laugh-lines", ("out", "in")),
        ("philtrum", "Philtrum volume", "mouth-philtrum-volume"),
    ])
    for lip in ("upper", "lower"):
        for key, label, stem, ends in [
            ("height", "Height", "height", ("decr", "incr")),
            ("width", "Width", "width", ("decr", "incr")),
            ("volume", "Volume", "volume", ("decr", "incr")),
            ("outer", "Outer contour", "ext", ("down", "up")),
            ("middle", "Middle contour", "middle", ("down", "up")),
        ]:
            add(lip + "_lip_" + key, "Mouth", lip.capitalize() + " lip · " + label,
                "mouth", "mouth-" + lip + "lip-" + stem, ends)
    pairs("Jaw & chin", "chin", [
        ("chin_width", "Chin width", "chin-width"),
        ("jaw_width", "Jaw bone width", "chin-bones"),
        ("chin_cleft", "Chin cleft", "chin-cleft"),
        ("chin_height", "Chin height", "chin-height"),
        ("jaw_drop", "Jaw height", "chin-jaw-drop"),
        ("jaw_projection", "Jaw projection", "chin-prognathism"),
        ("chin_projection", "Chin prominence", "chin-prominent"),
    ])
    add("chin_triangle", "Jaw & chin", "Triangular chin", "chin", "chin", ("", "triangle"))
    for side in ("l", "r"):
        for group, directory, entries in [
            ("Eyes", "eyes", [
                ("size", "Eye size", "eye-scale"),
                ("height", "Eye height", "eye-trans", ("down", "up")),
                ("spacing", "Eye spacing", "eye-trans", ("in", "out")),
                ("inner_corner", "Inner corner", "eye-corner1", ("down", "up")),
                ("outer_corner", "Outer corner", "eye-corner2", ("down", "up")),
                ("epicanthus", "Epicanthic fold", "eye-epicanthus", ("out", "in")),
                ("fold_angle", "Lid fold angle", "eye-eyefold-angle", ("down", "up")),
                ("fold_curve", "Lid fold curvature", "eye-eyefold", ("concave", "convex")),
                ("fold_height", "Lid fold height", "eye-eyefold", ("down", "up")),
                ("opening_inner", "Inner lid opening", "eye-height1"),
                ("opening_middle", "Middle lid opening", "eye-height2"),
                ("opening_outer", "Outer lid opening", "eye-height3"),
                ("upper_depth", "Upper lid depth", "eye-push1", ("in", "out")),
                ("lower_depth", "Lower lid depth", "eye-push2", ("in", "out")),
                ("bag_volume", "Under-eye volume", "eye-bag"),
                ("bag_height", "Under-eye height", "eye-bag-height"),
                ("bag_depth", "Under-eye depth", "eye-bag", ("in", "out")),
            ]),
            ("Cheeks", "cheek", [
                ("bone", "Cheekbone", "cheek-bones"),
                ("inner", "Inner cheek", "cheek-inner"),
                ("height", "Cheek height", "cheek-trans", ("down", "up")),
                ("volume", "Cheek volume", "cheek-volume"),
            ]),
            ("Ears", "ears", [
                ("size", "Ear size", "ear-scale"),
                ("depth", "Ear depth", "ear-scale-depth"),
                ("height", "Ear height", "ear-scale-vert"),
                ("position", "Vertical position", "ear-trans", ("down", "up")),
                ("projection", "Forward position", "ear-trans", ("backward", "forward")),
                ("rotation", "Ear rotation", "ear-rot", ("backward", "forward")),
                ("flap", "Ear flap", "ear-flap"),
                ("lobe", "Earlobe", "ear-lobe"),
                ("wing", "Ear wing", "ear-wing"),
            ]),
        ]:
            name = {"Eyes": "eye", "Cheeks": "cheek", "Ears": "ear"}[group]
            for key, label, stem, *ends in entries:
                add(f"{name}_{key}_{side}", group, label, directory, side + "-" + stem,
                    ends[0] if ends else ("decr", "incr"), side)
        for shape in ("pointed", "round", "square", "triangle"):
            add(f"ear_shape_{shape}_{side}", "Ears", shape.capitalize() + " ear",
                "ears", side + "-ear-shape", ("", shape), side)
    if include_asymmetry:
        pairs("Asymmetry", "asym", [
            ("asym_brow_height", "Brow height balance", "asym-brown-1", ("l", "r")),
            ("asym_brow_spacing", "Brow lateral balance", "asym-brown-2", ("l", "r")),
            ("asym_nose_tip", "Nose tip offset", "asym-nose-1", ("l", "r")),
            ("asym_nose_lower", "Lower nose offset", "asym-nose-3", ("l", "r")),
            ("asym_nose_bridge", "Nose bridge offset", "asym-nose-4", ("l", "r")),
            ("asym_mouth_shift", "Mouth lateral offset", "asym-mouth-2", ("l", "r")),
            ("asym_jaw_balance", "Jaw balance", "asym-jaw-1", ("l", "r")),
            ("asym_chin_shift", "Chin lateral offset", "asym-jaw-3", ("l", "r")),
            ("asym_temple_shift", "Temple lateral balance", "asym-temple-1", ("l", "r")),
            ("asym_skull_top", "Upper skull balance", "asym-top-1", ("l", "r")),
        ])
    return rows


def write_runtime_catalog(path, rows):
    """Keep the editor, DNA, exporter and tests on one parameter contract."""
    identifiers = [row["id"] for row in rows]
    assert len(identifiers) == len(set(identifiers))
    metadata = {row["id"]: {key: row[key] for key in ("group", "label", "side", "one_sided")}
                for row in rows}
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        'extends RefCounted\n## Generated by tools/human/export_foundation.py; do not edit.\n\n'
        + 'const PARAMETERS: Array[String] = ' + json.dumps(identifiers, indent=2) + '\n'
        + 'const V1_PARAMETERS: Array[String] = ' + json.dumps(V1) + '\n'
        + 'const V2_PARAMETERS: Array[String] = ' + json.dumps(
            [row["id"] for row in build_catalog(include_asymmetry=False)]) + '\n'
        + 'const META: Dictionary = {\n'
        + ''.join('\t' + json.dumps(key) + ': ' + json.dumps(value) + ',\n'
                  for key, value in metadata.items()) + '}\n',
        encoding="utf-8")
