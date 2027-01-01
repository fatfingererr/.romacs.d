# Romacs exit reports on Windows

Start Romacs with `scripts/start-romacs.ps1 -Editor <path-to-romacs-vm-gui.exe>`.
Use the executable in the installed Romacs package's `bin` directory. Use
this launcher again after an abnormal exit to open `*Romacs Exit Report*`
automatically once the startup windows are ready. Use `M-x my/exit-report`
to reopen the latest report.

The launcher saves the process exit code and both output streams in
`%LOCALAPPDATA%\romacs\exit-reports` for each nonzero exit. The original files
remain available after the report is displayed. A normal exit removes that
run's logs. The launcher must stay alive to record the exit code.
