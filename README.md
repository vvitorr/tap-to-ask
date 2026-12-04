# Visual Assistant

iOS app (SwiftUI) that describes the surroundings by camera and voice, with a FastAPI backend.

## Backend

    cd backend && uv run uvicorn app.main:app --reload
    cd backend && uv run pytest -q

## Xcode project

    brew install xcodegen
    xcodegen
    open VisualAssistant.xcodeproj

## Detection model

`App/Models/yolo.mlpackage` is YOLO11n (Core ML, NMS included, 640x640), committed to the repo. Regenerate it with:

    uv run --no-project --python 3.12 --with ultralytics --with coremltools --with "torch==2.7.0" --with "numpy<2.4" tools/export_yolo.py

torch is pinned to 2.7 (coremltools 9 breaks on newer torch). The weights come from Ultralytics and are licensed AGPL-3.0, so check that licence before distributing the app.
