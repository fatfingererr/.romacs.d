# .romacs.d
Personal configuration for Romacs, the Emacs-compatible Lisp machine

## Install

Romacs reads `~/.config/romacs/init.el`. This repository keeps the real
configuration in its own `init.el`, and that file only loads it.

On Windows, clone the repository and run the installer once:

```powershell
git clone https://github.com/fatfingererr/.romacs.d.git $env:USERPROFILE\.romacs.d
powershell -ExecutionPolicy Bypass -File $env:USERPROFILE\.romacs.d\install.ps1
```

- `install.ps1` finds the init file the way Romacs does:
  `%XDG_CONFIG_HOME%\romacs\init.el`, else `%HOME%\.config\romacs\init.el`,
  else `%USERPROFILE%\.config\romacs\init.el`.
- If that file is missing, the installer creates it. If it exists, the
  installer appends one `load` line at the end.
- It also downloads the pinned Windows tools into `bin/` through
  `scripts/install-portable-tools.ps1`. The installer checks archive SHA-256
  hashes. A download failure reports the tool and URL. Run the installer again
  to repair an incomplete installation. Add `-DryRun` to preview changes.
- Restart Romacs afterwards.

The Windows tools are [clangd 23.1.0](https://github.com/clangd/clangd/releases/tag/23.1.0),
[GNU Emacs etags 30.2](https://ftp.gnu.org/gnu/emacs/windows/emacs-30/),
and [Hunspell 1.7.3](https://github.com/iquiw/hunspell-binary/releases/tag/v1.7.3).
Hunspell includes the [LibreOffice English dictionary](https://github.com/LibreOffice/dictionaries/tree/79195b017e6d70151337856c59e7d13d311d6630/en).
The extracted tools and their notices stay under the Git-ignored `bin/` directory.

On Linux or macOS, clone the repository and add its load line to the Romacs
init file. The commands below use a checkout in your home directory.

```sh
git clone https://github.com/fatfingererr/.romacs.d.git "$HOME/.romacs.d"
romacs_config="${XDG_CONFIG_HOME:-$HOME/.config}/romacs"
mkdir -p "$romacs_config"
load_line='(load (expand-file-name "~/.romacs.d/init.el") nil t)'
if ! grep -Fqx "$load_line" "$romacs_config/init.el" 2>/dev/null; then
  printf '\n%s\n' "$load_line" >> "$romacs_config/init.el"
fi
```

If you clone elsewhere, use the path to that checkout's `init.el` in the
load line.

## Layout

- `init.el`: loads each module in `lisp/` by path, in order. `lisp/` stays off the load path: names such as `org.el` and `files.el` would shadow GNU's libraries.
- `install.ps1`: makes Romacs load `init.el` on Windows.
- `memo.org`: a private memo, opened at startup. It is ignored by Git, as this repository is public.
- `lisp/`: one module per concern, ported from the old Spacemacs layer.
- `snippets/`: yasnippet snippets by major mode (C++, Emacs Lisp, Markdown, Org, Rust, and agent chat prompts). Markdown's are under `romacs-markdown-mode/`, the mode Romacs gives Markdown buffers: `markdown-mode` is an alias of it, so a `.yas-parents` naming `markdown-mode` would make a cycle. Rust's are under `rust-ts-mode/`, the mode Romacs gives `.rs` files with its bundled grammar. Prompt snippets for agent chats are under `romacs-agent-composer-mode/`; `snippets.el` turns yasnippet on in the composer, which `yas-global-mode` passes over (its buffer name starts with a space).

| Module | What it holds |
|---|---|
| `defaults.el` | spell checking, auto-save and lock files off, file types, the Python shell |
| `ui.el` | font size, moving between windows with `M-<arrow>` |
| `agents.el` | Romacs agent harness arguments and accounts |
| `agent-context.el` | [query-romacs](skills/query-romacs/SKILL.md) for local agent sessions, with on-demand buffer, syntax and symbol queries |
| `agent-elisp.el` | Elisp syntax trees, scope analysis and bounded queries for definitions, references, calls and configuration links |
| `agent-project.el` | Project inventories, live input snapshots, saved-file checks and local workspace setup |
| `agent-runtime.el`, `agent-plan.el` | versioned shared reports and [selective handoffs](skills/manage-romacs-plan/SKILL.md) |
| `agent-logic.el`, `agent-logic-view.el` | [executable skill](skills/logical-reasoning/SKILL.md), [architecture](docs/tractatus-runtime/ARCHITECTURE.md) and evidence inspector. Try `M-x my/logic-demo` |
| `agent-runtime-work.el`, `agent-runtime-tree.el` | [Domain logic](skills/domain-logic/SKILL.md) by [Tractatus chapter](docs/tractatus-runtime/EMACS_UI_DESIGN.md#runtime-tree). Press `M-m f e t`, then `a` to expand, `x` for domain sessions, `d` for diagnostics or `f` for the full registry |
| `packages.el` | third-party packages: `use-package`, installed from Git with `:vc` |
| `wakatime.el` | WakaTime coding time; the key stays in `~/.wakatime.cfg` |
| `snippets.el` | yasnippet, with the snippets in `snippets/` |
| `org.el` | Org editing and Babel settings, HTML export colours, subtree to TASK.org |
| `editing.el` | timestamps, revision lines, aligning `;` and `,` |
| `emoticon.el` | emoticons by name and by number |
| `jump.el` | C++ jumps between `Class::name` definitions and uses |
| `files.el` | finding files from home, opening Google |
| `window.el` | splitting a window and selecting the new one |
| `follow-tail.el` | keeping a buffer's windows at its end, as `tail -f`; a command in it pauses that for 5 seconds |
| `memo.el` | opening `memo.org` at startup |
| `keys.el` | every personal key: the `M-m` leader and kept Spacemacs keys |

## Startup layout

Romacs opens two columns sized to the frame. The top quarter of the left
column holds System Monitor and Limits side by side. The rest of the left
column splits evenly between `*scratch*` and the agent board. The right
column splits evenly between the Taiwan forecast and `memo.org`. Startup
selects the memo.

## Elisp naming

Use `my/` for personal configuration functions and keep the full
name to 20 characters, counting `my/` and punctuation. Keep a recognizable
word for the operation and add a docstring that spells out any abbreviation.
Explain arguments, effects and relevant keybindings where they help the
caller. Use `C-h f` to read a function's docstring.

- `my/reload-init` reloads the startup file and rebuilds the leader keymap.
  Press `M-m f e R` after saving configuration edits.
- `my/agent-search` searches Elisp source and sees edits in visiting buffers.
  `my/agent-rg` searches or lists files on disk.
- `my/project-init` sets up a Git worktree's local `.romacs/` directory.
  `my/def-skill-fn` and `my/def-skill-macro` declare project operations.
- `my/runtime-tree` opens the runtime browser. Its `my/tree-…` commands
  navigate or filter the tree. `my/sysmon-…` names belong to the Windows
  resource dashboard, and `my/cmd-hist-…` names belong to keyboard history.

## Project-local Romacs files

Keep shared helpers independent of a particular checkout. Every Git project
uses its own `.romacs/` for local Elisp, build recipes and project rules.
Before writing them, run `M-x my/project-init` on the worktree
root or call `(my/project-init root)`. The command adds
`/.romacs/` to Git's local `info/exclude` once, checks it with Git and creates
the directory. It rejects tracked files and leaves team ignore rules alone.
Linked worktrees can share the same Git exclude file. Local helpers do not
travel with a clone. Load only reviewed files explicitly in the intended project.

## Packages

Each package module declares its package with `use-package` and `:vc`, its
Git repository. The first start clones what is missing into
`~/.config/romacs/elpa`. Romacs's Windows build makes no network connections
of its own yet, so package.el cannot fetch from MELPA there; git connects by
itself.

Weather is optional. It uses `wttrin` and `xterm-color` from the
installed package path or local checkouts in `.eask/wttrin` and
`.eask/xterm-color`. The installer does not populate `.eask/`.

The Codex Git-profile launcher (`C-x C-a n`) requires a `romacs-git`
permissions profile in the new machine's `~/.codex/config.toml`. Regular
Codex sessions use the workspace sandbox without that profile.

## Keys

`M-m` is the leader, as in Spacemacs's Emacs style. Groups: `b` browse,
`f` file, `i` insert (`i s` inserts a snippet, `i S n` makes one), `j` jump,
`w` window and view, `x` misc. See
`lisp/keys.el` for the full list.
