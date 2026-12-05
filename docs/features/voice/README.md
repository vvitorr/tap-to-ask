# Voice

Answers are spoken with a natural Gemini voice, sentence by sentence, while they are still arriving. Questions can be asked by holding the mic button.

## Spoken answers

![Streamed voice](diagrams/streamed-voice-sequence.svg)

- `Speaker` (`App/Voice/`) receives the answer as it streams: `beginStream()`, `feed(delta)` for each chunk, `endStream()`.
- `sentenceBreak` (VACore) cuts at a newline, or at `. ! ? …` followed by a space (also after a closing quote or bracket). It never cuts before 12 characters, so "Sr. Silva" or "1. Garrafa" stay in one piece, and "3.5" is never cut. The name line is short and ends with a newline, so it is spoken first.
- Each sentence is converted by the backend (`POST /tts`). At most 3 downloads are in flight, and the audio plays in order.
- Markdown marks (`*`, backticks, heading `#`) are removed before speaking.
- If a download fails, that sentence and the rest of the answer use the iPhone voice (`AVSpeechSynthesizer`, best installed voice for the language), so the voice does not alternate within one answer.

![Speaker states](diagrams/speaker-state.svg)

`stop()` interrupts at once, releases the audio session and closes the stream: late deltas of the same answer are ignored. It runs when a new answer or OCR starts, when the mic is pressed, when the app leaves the foreground, on an error mid-answer, and on a new conversation. Interruptions such as a call or Siri cancel the current utterance, and the queue moves on.

## Server-side fallback

![TTS fallback](diagrams/tts-fallback-sequence.svg)

`GeminiTTS` (`backend/app/tts.py`) calls Gemini `generateContent` with `responseModalities: ["AUDIO"]` and the `TTS_VOICE` voice; the language is detected from the text.

- Models in `TTS_MODEL` are tried in order. On a network error, `404` (retired model), `429` (quota) or any `5xx`, the next model is tried and the failing one is skipped for 60 s, so later sentences do not repeat the failed attempt. If every model is in cooldown, all are tried again.
- `400`, `401` and `403` fail at once: the key and the request are the same for every model.
- Each attempt has a 10 s read timeout (5 s to connect). The phone gives up on `/tts` after 15 s, so a long fallback chain can end in the iPhone voice. One HTTP client is reused, so sentences do not pay a new TLS handshake.
- Newer models return a WAV; older ones return raw 24 kHz PCM, which is wrapped in a WAV header.

## Questions by voice

![Push to talk](diagrams/push-to-talk-sequence.svg)

- Hold the mic button to talk; release to send. Recognition (`SpeechListener`, Speech framework) runs on the device when the language supports it, in the language chosen in Settings.
- `Speaker.stop()` always runs before recording starts: the app never talks over the user.
- Release calls `finish()`, which waits up to 2 s for the final transcript. The text is sent only if the user released the button. An interruption before release, the app leaving the foreground, or a new press discards it. An empty transcript sends nothing.

## Code and tests

`App/Voice/{Speaker,SpeechListener}.swift`, `App/UI/PushToTalkButton.swift`, `Packages/VACore/Sources/VACore/Voice/{Sentences,VoiceLanguage}.swift`, `backend/app/tts.py`. Tests: `SentencesTests`, `VoiceTests`, backend `tests/test_tts.py`.
