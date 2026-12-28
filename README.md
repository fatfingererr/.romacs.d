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
- Running it again changes nothing. Add `-DryRun` to see what it would do.
- Restart Romacs afterwards.

On Linux or macOS, add the same line yourself:

```sh
mkdir -p ~/.config/romacs
echo '(load (expand-file-name "~/.romacs.d/init.el") nil t)' >> ~/.config/romacs/init.el
```

## Layout

- `init.el`: the configuration.
- `install.ps1`: makes Romacs load `init.el` on Windows.
