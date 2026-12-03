# video-lesson

A ~4 min narrated, animated video of any concept or source (a topic, a link, a PDF, or a `lesson.html`), plus a theater page with chapters and concept markers.

```txt
/video-lesson what-is-an-eval
/video-lesson https://hamel.dev/blog/posts/evals/ --tts elevenlabs --voice <voice-id>
```

Output: `./lessons/<slug>/video.mp4` and `video.html`.

**Needs** Python 3.10+, Node 18+ and ffmpeg. `scripts/install.sh video-lesson` runs [`scripts/setup.sh`](scripts/setup.sh) once (a venv with Kokoro and faster-whisper, `npm install` in `engine/`).

| Concern | How | Decision |
|---|---|---|
| Voice | Local Kokoro by default; any narrator is one `tts/<name>.py`; ElevenLabs with `--tts elevenlabs` and `ELEVENLABS_API_KEY` in your shell | [ADR 003](../../../docs/adr/003-open-source-by-default.md) |
| Sync | faster-whisper word times, so animation follows any voice | [ADR 003](../../../docs/adr/003-open-source-by-default.md) |
| Check | `scripts/review.sh` must exit 0 before the video is done | |

<img src="../../../docs/assets/example-video.gif" alt="video-lesson: a 50-case dataset runs through the prompt and a grader, scoring 45/50" width="720">

<sub>14 s of the 4 min video made from `/lesson what is an eval`.</sub>

Renders with [Remotion](https://www.remotion.dev/license), free for individuals and companies up to 3 people. Fonts: SIL OFL 1.1. Voice: [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), Apache 2.0.
