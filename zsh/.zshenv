# zsh equals expansion treats an unquoted word starting with `=` as `=command`,
# so `echo ====` fails with "===== not found". Disable it for every shell
# invocation, including non-interactive `zsh -c` used by tooling.
unsetopt equals
