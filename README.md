# Visual Assistant

iOS app (SwiftUI) that describes the surroundings by camera and voice, with a FastAPI backend.

## Backend

    cd backend && uv run uvicorn app.main:app --reload
    cd backend && uv run pytest -q

## Xcode project

    brew install xcodegen
    xcodegen
    open VisualAssistant.xcodeproj
