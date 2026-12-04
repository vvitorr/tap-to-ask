"""Export YOLO to Core ML. Run: uv run --no-project --python 3.12 --with ultralytics --with coremltools --with "torch==2.7.0" --with "numpy<2.4" tools/export_yolo.py"""
import shutil
import sys
import tempfile
from pathlib import Path

from ultralytics import YOLO

weights = sys.argv[1] if len(sys.argv) > 1 else "yolo11n.pt"
dest = Path(__file__).resolve().parent.parent / "App" / "Models" / "yolo.mlpackage"

with tempfile.TemporaryDirectory() as tmp:
    # Run inside tmp so the downloaded weights and export land outside the repo.
    import os
    os.chdir(tmp)
    out = Path(YOLO(weights).export(format="coreml", nms=True, imgsz=640)).resolve()
    shutil.rmtree(dest, ignore_errors=True)
    shutil.move(str(out), dest)
print(dest)
