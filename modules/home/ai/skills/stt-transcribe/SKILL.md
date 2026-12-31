---
name: stt-transcribe
description: Transcribe audio files (voice memos, recordings, MP3/M4A/WAV) to text with the local speech-to-text models. Use when the user gives an audio file and asks what is said, wants a transcript, or wants to check a generated voice clip or song against its script.
---

Use this skill when the user wants text from audio. The end state is the transcript, reported with the model used and any words you doubt.

Fixed values:
- Tool: `@stt@`. Make every call through it. `stt` below means this path.
- Endpoint: the base URL in `$STT_API` (llama-swap). Point at another machine with `stt --api URL ...` or by setting `STT_API`. `--api` goes before the subcommand. Use it only when the user names another machine.
- `stt transcribe FILE... [--model M] [--language L] [--json]` prints each transcript to stdout and the model and timing to stderr. With several files, each transcript follows a `== path` line. `--json` prints the full response.
- `stt transcribe FILE --words` prints `{"text": ..., "words": [{"word", "start", "end"}]}` with times in seconds, for captions or syncing. Use it with one file and without `--model`.
- `stt models` lists the speech-to-text models the endpoint serves. Run it when a model name fails.
- Any common audio format works. The server converts to 16 kHz mono itself, so do not pre-convert.

Models:
- `cohere-nano`: the default. Punctuated and keeps fillers. Slower than most (about 0.7x the clip's length).
- `cohere-transcribe`: the larger Cohere model, and much faster (seconds for a minute of audio). Use it for long recordings.
- `qwen3-asr`: fast alternative. It may add quotation marks around what it takes for reported speech.
- `nemotron-asr`: fast multilingual alternative. It drops some commas and doubles spaces after periods.
- `parakeet` (Parakeet TDT 0.6B v3; also answered by `stt` and `whisper-1`): the fastest. It is the model behind `--words`.
- `crisperwhisper`: the most verbatim, and marks fillers as `[UM]` and `[UH]`. Use it when the user wants a word-for-word transcript. About 0.7x the clip's length. Its weights are non-commercial.

Steps:

1. Run `stt transcribe` with the default model. Pass `--language` only when the audio is not English. For a recording over 10 minutes, use `--model cohere-transcribe`, because the default can exceed the 600s request timeout.

2. Read the transcript against what you know. Names, acronyms, and technical terms are the likeliest errors. Name each one you doubt in your report instead of silently fixing it.

3. When the user needs verbatim text, or the transcript looks cleaned up too much, rerun with `--model crisperwhisper` and report the differences.

4. Report the transcript, or the path of the file you saved it to when it is long. Save a long transcript as `<audio-name>.txt` beside the audio. Leave audio and transcripts out of git.

5. To check a generated clip against its script, transcribe it and compare word by word. Whisper-style models mishear unusual names, so flag mismatches for the user's ear instead of declaring a failure.

When something fails:
- Timeout or a slow first call: the model is loading, or the user's chat model evicts it. Wait, then rerun.
- `HTTP 400` on a valid file: the file may be empty or truncated. Check its size and duration with ffprobe.
- Model not found: run `stt models` and use a name it prints.
