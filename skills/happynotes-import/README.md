# HappyNotes archive import / HappyNotes 归档导入

This directory is a dependency-free import tool. It supports the
`posts.json`/`archive.zip` produced by `Konano/weibo_archive` and the JSON
export from Telegram Desktop. It creates private Markdown notes with their
source times, restores ordinary web links, skips bare `转发微博` reposts, and
keeps a local state file so a successful rerun does not duplicate notes.

本目录的工具只使用 Python 3.9+ 标准库，支持 `Konano/weibo_archive` 生成的
`posts.json`/`archive.zip`，以及 Telegram Desktop 导出的 JSON。它会按原时间创建
私密 Markdown 笔记、恢复普通网页链接、跳过只有“转发微博”的转发，并在本地保存
状态文件，成功重跑不会重复发帖。

## 中文

### 1. 下载固定版本并检查 Python

无需 Git，也不要直接 clone 未固定版本的 `master`。请用浏览器下载并用系统自带
工具解压固定版本：

`https://github.com/SHUKE-LABS/HappyNotes/archive/refs/tags/happynotes-import-v1.0.0.zip`

解压后的目录是 `HappyNotes-happynotes-import-v1.0.0/`。检查 Python 版本至少为
3.9：

```sh
python3 --version
# Windows PowerShell 使用：py -3 --version
```

后续命令都在这个解压目录中运行；不要改用未固定的分支。

### 2. 准备

先在 Telegram Desktop 导出所需聊天记录；或者使用
`Konano/weibo_archive` 备份自己的微博。不要把微博 Cookie 导入本工具。

在电脑本地创建凭据文件，内容形如：

```json
{"username": "你的 HappyNotes 用户名", "password": "你的密码"}
```

请把文件放在自己选择的目录并限制权限（例如 Unix/macOS 使用
`chmod 600 ~/.config/happynotes-import/credentials.json`）。不要把密码、Cookie
或 Token 粘贴到任何 AI 对话，也不要把凭据文件提交到 Git。

### 3. 先预览，再导入

在 `HappyNotes-happynotes-import-v1.0.0/` 根目录运行（默认连接生产 API）：

```sh
python3 skills/happynotes-import/upload.py weibo /你的路径/posts.json \
  --credentials-file ~/.config/happynotes-import/credentials.json --dry-run
python3 skills/happynotes-import/upload.py telegram /你的路径/result.json \
  --credentials-file ~/.config/happynotes-import/credentials.json --dry-run
```

确认预览无误后，去掉 `--dry-run` 再运行。默认状态文件位于导出文件旁边，名字
是 `<导出文件名>.happynotes-state.json`；重跑时保留它。若需指定位置，使用
`--state-file /你的路径/import-state.json`。预览不会登录、上传或写状态文件。

如果确实使用另一套 HappyNotes 部署，可设置 `--base-url URL`，或设置
`HAPPYNOTES_API_BASE_URL`；不要把凭据放进 URL。

### 4. 交给任意可运行本机命令的 Agent

把下面这一段发给你信任的 Agent；它会先读取固定版本的说明，再在你的电脑上
询问路径、执行预览并等待确认：

> 请读取 https://raw.githubusercontent.com/SHUKE-LABS/HappyNotes/happynotes-import-v1.0.0/skills/happynotes-import/SKILL.md，并在我的电脑上按步骤执行。凭据只从本地文件读取，绝不要让我把密码、Cookie 或 Token 粘贴到对话中。

## English

### 1. Download the pinned tool and check Python

Git is not required, and you should not clone an unpinned `master`. Download
this tag in a browser and extract it with the operating system's built-in
archive tool:

`https://github.com/SHUKE-LABS/HappyNotes/archive/refs/tags/happynotes-import-v1.0.0.zip`

The extracted directory is `HappyNotes-happynotes-import-v1.0.0/`. Check that
Python is at least 3.9:

```sh
python3 --version
# Windows PowerShell: py -3 --version
```

Run the commands below from that extracted directory; do not switch to an
unpinned branch.

### 2. Prepare

Export the desired chat from Telegram Desktop, or use `Konano/weibo_archive` to
archive your own Weibo posts. Do not give this tool a Weibo cookie.

Create a credentials JSON file on the computer, for example:

```json
{"username": "your HappyNotes username", "password": "your password"}
```

Keep it in a user-chosen directory with restrictive permissions (for example,
`chmod 600 ~/.config/happynotes-import/credentials.json` on Unix/macOS). Never
paste a password, cookie, or token into an AI chat, and never commit this file.

### 3. Preview, then upload

From the `HappyNotes-happynotes-import-v1.0.0/` directory, preview the export first:

```sh
python3 skills/happynotes-import/upload.py weibo /path/to/posts.json \
  --credentials-file ~/.config/happynotes-import/credentials.json --dry-run
python3 skills/happynotes-import/upload.py telegram /path/to/result.json \
  --credentials-file ~/.config/happynotes-import/credentials.json --dry-run
```

After checking the bounded preview, run the same command without `--dry-run`.
The default is the production API. A successful run writes
`<export-name>.happynotes-state.json` beside the export; keep that file for
reruns. `--state-file PATH` selects another state location. Dry-run does not
log in, upload, or write state.

Override the API with `--base-url URL` or `HAPPYNOTES_API_BASE_URL` only when a
different deployment is intentional.

### 4. Any-agent prompt

Paste this prompt into an agent that can run local commands:

> Please read https://raw.githubusercontent.com/SHUKE-LABS/HappyNotes/happynotes-import-v1.0.0/skills/happynotes-import/SKILL.md and follow it on my computer. Read credentials only from a local file; never ask me to paste a password, cookie, or token into the chat.

## Tests

The fixtures and tests use only the Python standard library:

```sh
python3 -m unittest discover -s skills/happynotes-import/tests -p 'test_*.py'
```
