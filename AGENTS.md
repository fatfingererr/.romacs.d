# Repository instructions

Keep personal Elisp function names under the `my/` namespace. Limit the
complete name to 20 characters, including `my/`, hyphens and other punctuation.
Keep names distinct and use recognizable abbreviations. Explain the full
operation, arguments and visible effects in the docstring. Document relevant
keybindings when a command has them.

When renaming a function, update callers, keymaps, hooks, advice, autoloads,
generated names, tests, skills and examples together. Verify that `M-m f e R`
still invokes `my/reload-init` and that the leader keymap works after reloading.
