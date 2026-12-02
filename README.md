<div align="center">

<img src="icon.png" width="88" alt="ZoomAI logo">

# ZoomAI

**Records, transcribes and summarizes Zoom meetings — on your own Windows PC.**

![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-local%20web%20app-009688?logo=fastapi&logoColor=white)
![Whisper](https://img.shields.io/badge/Speech--to--text-Whisper%20(Hebrew)-412991)
![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)
![Privacy](https://img.shields.io/badge/data-stays%20on%20your%20PC-2E74B5)

[Website](https://ronahari100.github.io/zoomai/) · [Privacy Policy](https://ronahari100.github.io/zoomai/privacy.html)

</div>

---

## What it does

ZoomAI is a free alternative to paid meeting assistants. It watches your calendar, joins your Zoom meetings as a bot, records them, and turns each meeting into a searchable transcript and a structured summary — while the audio never leaves your computer.

- **Joins meetings automatically** from Google Calendar (read-only OAuth) or iCal links, and asks before each recording ("Record" / "Skip" notification).
- **Records in the background** — captures *only Zoom's audio* (per-process WASAPI loopback), so you can keep working, listening to music or watching videos. Optional full **video** recording of the meeting window.
- **Local Hebrew transcription** with a fine-tuned Whisper model and **speaker diarization** ("Speaker 1", "Speaker 2"…, renameable).
- **AI transcript correction and summaries** — chronological topics, decisions and action items — using the provider the user chooses: Claude (account or API key) or Google Gemini (Google AI Pro account or a free AI Studio key).
- **Desktop experience:** system-tray app, Hebrew RTL web UI, Windows notifications, setup wizard, PDF export, full-text search, click-to-seek transcript.

## How it works

```mermaid
flowchart LR
    A[Google Calendar<br/>read-only OAuth] --> B[Scheduler]
    B -->|join link| C[Zoom desktop app]
    C -->|process-loopback audio<br/>+ window video| D[Recorder]
    D --> E[Whisper transcription<br/>+ speaker diarization]
    E --> F[AI correction & summary<br/>Claude / Gemini]
    F --> G[(Local folder:<br/>audio · transcript · summary · PDF)]
    G --> H[Local web UI + tray]
```

## Tech stack

| Area | Technologies |
|---|---|
| Backend | Python 3.12, FastAPI, Uvicorn, threading / job queue |
| Audio & video | Windows Process Loopback API (COM via `comtypes`), WASAPI, Windows Graphics Capture, FFmpeg (Intel Quick Sync) |
| Speech | `faster-whisper` (ivrit-ai Hebrew models), `sherpa-onnx` speaker diarization (pyannote + CAM++) |
| AI | Anthropic SDK, Google GenAI SDK, CLI integrations (Claude Code, Antigravity) |
| Integrations | Google Calendar API (OAuth 2.0, loopback flow), iCal, Zoom URI scheme, Windows toasts, system tray |
| Security | Localhost-only server with Host and custom-header checks (anti-CSRF / DNS-rebinding), DPAPI-encrypted secrets |
| Frontend | Vanilla JS single-page app, RTL design, light/dark themes |

## Privacy

ZoomAI has no servers and no accounts. Recordings, transcripts and settings stay on the user's computer; OAuth tokens and API keys are encrypted with Windows DPAPI. Only the transcript text is sent to the AI provider the user selects, under their own account. Calendar access is read-only. See the [Privacy Policy](https://ronahari100.github.io/zoomai/privacy.html).

## Status

Personal project, built and used daily. This repository hosts the project website and documentation; the application source code is currently private.

---

<div align="center">

Made by **Ron Nahari** · Computer Science student at The Open University of Israel · [LinkedIn](https://www.linkedin.com/in/ron-nahari-591b053a1/)

</div>
