# Detection and tracking

Boxes follow the objects in view in real time, on the device, without a network. Tapping a box selects that object.

## How it works

![Frame pipeline](diagrams/frame-pipeline.svg)

1. `CameraService` (`App/Camera/`) captures BGRA frames, rotated for the current orientation. The stream keeps only the newest frame: frames that arrive while a detection is running are dropped, not queued.
2. `CoreMLDetector` (`App/Detection/`) runs YOLO11n. Non-maximum suppression is part of the exported model; detections below 0.4 confidence are discarded. Boxes are normalised to the image.
3. `Tracker` (VACore) matches detections to tracks by IoU and label, gives them stable ids and smooths the boxes.
4. `SelectionTracker` (VACore) keeps the tapped id through short gaps and clears the selection after 5 consecutive frames without that object, so the yellow box does not blink.
5. `DetectionOverlay` (`App/UI/`) maps boxes to the aspect-fill preview with `CoordinateMapper`: white boxes for every track, a yellow box with the AI's name for the selected one.
6. `LiveContext` keeps the latest tracks and frame for the next question.

## Track lifecycle

![Track lifecycle](diagrams/track-lifecycle.svg)

| Parameter | Value | Effect |
|---|---|---|
| `iouThreshold` | 0.3 | Minimum overlap to match a detection to a track |
| `minHits` | 2 | A new detection must be seen twice before it is drawn: single-frame noise never appears |
| `maxMisses` | 6 | A track keeps its last box for up to 6 missed frames: boxes do not flicker out |
| `smoothing` | 0.5 | New box = halfway between the old and the detected one |

Equal-IoU ties are broken by index, so ids never swap at random between two overlapping objects of the same class.

## Tapping and accessibility

A tap on a box selects that track and starts [Tap to ask](../tap-to-ask/README.md). A tap on empty space clears the selection and the conversation.

With VoiceOver, each box is a button ("Objeto detetado: cup", or the AI's name once known) whose action analyses that object.

## Limits

- Only the 80 COCO classes get a box. The LLM can still name anything in a crop.
- The YOLO label (English, often too generic) is never shown: the box shows the AI's name instead.

## Code and tests

`App/Camera/CameraService.swift`, `App/Detection/CoreMLDetector.swift`, `App/UI/DetectionOverlay.swift`, `Packages/VACore/Sources/VACore/{Tracker,SelectionTracker,CoordinateMapper}.swift`. Tests: `TrackerTests`, `SelectionTrackerTests`, `DetectionTests` in `Packages/VACore/Tests/VACoreTests/`.
