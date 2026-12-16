<div align="center">

<img src="icon.png" width="88" alt="ZoomAI logo">

# ZoomAI

**Records, transcribes and summarizes Zoom meetings — on your own Windows PC.**

![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-local%20web%20app-009688?logo=fastapi&logoColor=white)
![Whisper](https://img.shields.io/badge/Speech--to--text-Whisper%20(Hebrew)-412991)
![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)
![Privacy](https://img.shields.io/badge/data-stays%20on%20your%20PC-2E74B5)

**[⬇ Download ZoomAI for Windows](https://github.com/ronahari100/ZoomAI/releases/latest/download/ZoomAI-Setup.exe)**

[Website](https://zoomai.shabbatron.com/) · [Privacy Policy](https://zoomai.shabbatron.com/privacy.html) · [Releases](https://github.com/ronahari100/ZoomAI/releases)

</div>

---

## What it does

ZoomAI is a free alternative to paid meeting assistants. It watches your calendar, joins your Zoom meetings as a bot, records them, and turns each meeting into a searchable transcript and a structured summary — while the audio never leaves your computer.

- **Joins meetings automatically** from Google Calendar (read-only OAuth) or iCal links, and asks before each recording ("Record" / "Skip" notification).
- **Record only, transcribe, or summarize — your choice:** recording and local transcription use no AI tokens at all; only the optional summary does.
- **Records in the background** — captures *only Zoom's audio* (per-process WASAPI loopback), so you can keep working, listening to music or watching videos. Optional full **video** recording of the meeting window.
- **Hear the meeting or not — your choice:** while the bot records on its own, the meeting can play normally, quietly, or not at all (Zoom alone is silenced; your other sounds keep playing). The recording keeps full quality either way (32-bit float capture).
- **Asks, then gets out of the way:** a "Record / Skip" notification appears a few minutes before each calendar meeting and disappears by itself once the bot joins.
- **Zoom stays behind your windows:** during a recording the meeting window sits behind whatever you're working on, never on top. Bring it forward or send it back from the app or the tray icon. Minimizing Zoom is turned into "send to back", so the video keeps recording. Stopping a recording always asks first.
- **Local Hebrew transcription** with a fine-tuned Whisper model and **speaker diarization** ("Speaker 1", "Speaker 2"…, renameable).
- **AI transcript correction and summaries** — chronological topics, decisions and action items — using the provider the user chooses: Claude (account or API key) or Google Gemini (Google AI Pro account or a free AI Studio key).
- **University course sites & syllabi** — built-in support for **The Open University (OPAL)**, **Ben-Gurion University (Moodle)**, **Ariel University (Moodle)**, and shared **Google Drive** course folders: browse lessons by semester/year, course and topic, record or download in batches, follow courses for new lectures automatically, and auto-import course syllabi into course settings for more accurate technical transcripts and summaries.
- **Desktop & iPad experience:** system-tray app, Hebrew RTL & English web UI, paired iPad/tablet handwriting notebooks synced to recordings, Windows notifications, setup wizard, PDF export, full-text search, click-to-seek transcript.

## Choose what happens after a recording

Not every meeting needs an AI summary. In **Settings → "What to do after the recording"** (or per meeting, from the home screen) you choose one of three options:

| Option | What you get | AI tokens |
|---|---|---|
| **Recording only** | Audio, or full video of the meeting | **None** — no processing at all |
| **Recording + transcript** | Recording + full transcript with speakers and timestamps + transcript PDF | **None** — transcription runs locally on your PC |
| **Recording + transcript + summary** *(default)* | All of the above + AI-corrected transcript + structured summary | Yes (see below) |

A meeting saved as *recording only* can be transcribed and summarized later with one click on its page.

### Estimated AI usage

Only the transcript correction and the summary use AI. Recording, transcription and speaker identification always run on your computer and use **zero tokens**. Estimates, based on a Hebrew lecture (about 10,000 words per hour of speech):

| Meeting length | Transcript correction | Summary | Total |
|---|---|---|---|
| 1 hour | ~50K tokens | ~30K tokens | **~80K tokens** |
| 3 hours | ~150K tokens | ~90K tokens | **~250K tokens** |

Turning off *transcript correction* in the settings saves about 60% of the usage; the summary still works. With a Google AI Pro or Claude Pro subscription, a one-hour meeting usually fits well within the plan's limits.

## Install

**Requirements:** Windows 10 or 11, the Zoom desktop app, and one way to write summaries: a Claude account (Pro or higher), a Google account (including Google AI Pro), a free [Google AI Studio](https://aistudio.google.com/app/api-keys) key, or an Anthropic API key.

1. [Download `ZoomAI-Setup.exe`](https://github.com/ronahari100/ZoomAI/releases/latest/download/ZoomAI-Setup.exe) and double-click it. If Windows shows "Windows protected your PC", click "More info" → "Run anyway". No admin rights needed.
2. In the installer, choose who writes the summaries: Google, Claude or both (a tool that's already installed isn't installed again). The first install takes 10–20 minutes, mostly downloads (Python, FFmpeg and the 1.6 GB speech model), with a progress bar for every step. At the end you can tick "start ZoomAI with Windows".
3. On first launch, a setup wizard walks you through the bot name, connecting your calendar, Zoom settings, the AI provider and a test recording.

Prefer a zip? [`ZoomAI.zip`](https://github.com/ronahari100/ZoomAI/releases/latest/download/ZoomAI.zip): extract it to a permanent folder and double-click **`התקנה.cmd`**.

To connect your calendar, paste its secret iCal address: in [Google Calendar settings](https://calendar.google.com/calendar/r/settings), click your calendar → "Integrate calendar" → copy "Secret address in iCal format". Outlook calendars work too (publish the calendar and copy the ICS link).

The app's interface is in Hebrew or English.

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

ZoomAI has no servers and no accounts. Recordings, transcripts and settings stay on the user's computer; OAuth tokens and API keys are encrypted with Windows DPAPI. Only the transcript text is sent to the AI provider the user selects, under their own account. Calendar access is read-only. See the [Privacy Policy](https://zoomai.shabbatron.com/privacy.html).

## Status

Personal project, built and used daily. This repository hosts the project website, documentation and the downloadable releases.

---

<div align="center">

Made by **Ron Nahari** · Computer Science student at The Open University of Israel · [LinkedIn](https://www.linkedin.com/in/ron-nahari-591b053a1/)

</div>
