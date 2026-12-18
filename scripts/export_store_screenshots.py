#!/usr/bin/env python3
"""Export only named App Store captures from an xcresult attachment manifest."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

NAMES = ["store-01-library", "store-02-routine", "store-03-workout", "store-04-challenge", "store-05-history"]


def attachments(value):
    if isinstance(value, dict):
        if "exportedFileName" in value:
            yield value
        for item in value.values():
            yield from attachments(item)
    elif isinstance(value, list):
        for item in value:
            yield from attachments(item)


def export(result, output, family):
    expected = {"iphone": (1320, 2868), "ipad": (2064, 2752)}[family]
    with tempfile.TemporaryDirectory(prefix="tempo-store-captures-") as folder:
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result), "--output-path", folder], check=True, stdout=subprocess.DEVNULL)
        manifest = json.loads((Path(folder) / "manifest.json").read_text())
        records = list(attachments(manifest))
        output.mkdir(parents=True, exist_ok=True)
        exported = []
        for name in NAMES:
            matches = [record for record in records if name in record.get("suggestedHumanReadableName", "") and record["exportedFileName"].endswith(".png")]
            if len(matches) != 1:
                raise SystemExit(f"Expected one {name} capture, found {len(matches)}")
            source = Path(folder) / matches[0]["exportedFileName"]
            data = source.read_bytes()
            size = struct.unpack(">II", data[16:24])
            if size != expected:
                raise SystemExit(f"Unexpected dimensions for {name}: {size}")
            destination = output / (name + ".png")
            shutil.copyfile(source, destination)
            exported.append({"file": destination.name, "width": size[0], "height": size[1], "sha256": hashlib.sha256(data).hexdigest(), "data": "synthetic"})
        (output / "manifest.json").write_text(json.dumps({"family": family, "captures": exported}, indent=2) + "\n")
        print(f"Exported five {family} screenshots.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("result", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--family", choices=["iphone", "ipad"], required=True)
    args = parser.parse_args()
    export(args.result, args.output, args.family)
