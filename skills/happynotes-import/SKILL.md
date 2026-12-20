---
name: happynotes-import
description: Import Sina Weibo or Telegram Desktop exports into private HappyNotes notes.
---

# HappyNotes archive import

Use this skill when a reader wants to move a Sina Weibo or Telegram export into
HappyNotes. It is vendor-neutral: use the local `python3` command and explain
what each command will do before running it.

## Safety rules

- Ask which source the reader has and where its export is stored.
- Never ask the reader to paste a password, cookie, bearer token, or credential
  file contents into the chat. Credentials must stay in a local JSON file or a
  local environment variable pointing to that file.
- Imports are always private. Do not change `isPrivate` or suggest a public
  import.
- Run the dry-run first. It does not log in, call the API, or write the state
  file. Show the reader the bounded preview and let them correct the source
  path before uploading.
- Keep the state file next to the export (or at the explicit `--state-file`)
  and do not delete it when retrying. It prevents successful notes from being
  posted again.

## Get the pinned tool

1. Check for Python 3.9 or newer (`python3 --version`; on Windows PowerShell,
   use `py -3 --version`). Do not use an older Python.
2. Download the pinned ZIP in a browser or with any ordinary HTTP downloader:
   `https://github.com/SHUKE-LABS/HappyNotes/archive/refs/tags/happynotes-import-v1.0.0.zip`.
   Extract it with the operating system's built-in archive tool; Git is not
   required. Work from the extracted
   `HappyNotes-happynotes-import-v1.0.0/` directory, never from an unpinned
   `master` checkout.

## Procedure

1. For Weibo, ask the reader to export with `Konano/weibo_archive`, then use
   its `posts.json` or `archive.zip`. For Telegram, use Telegram Desktop's
   **Export chat history** JSON for the desired channel or Saved Messages.
2. Ask the reader to create a local credentials file such as
   `~/.config/happynotes-import/credentials.json` with `username` and
   `password`, and to restrict its permissions. Never display that file.
3. From the extracted release directory, preview the selected export:

   ```sh
   python3 skills/happynotes-import/upload.py weibo /path/to/posts.json \
     --credentials-file ~/.config/happynotes-import/credentials.json --dry-run
   # or: telegram /path/to/result.json
   ```

4. After the reader confirms the preview, rerun the same command without
   `--dry-run`. The default API is production; use `--base-url` only when the
   reader explicitly needs another HappyNotes deployment.
5. If the command stops, rerun it with the same input and state file. Report
   only the count and source IDs; never report credentials or bearer tokens.
