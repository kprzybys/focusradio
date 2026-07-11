# bash completion for focusradio
#
# Install: copy or symlink this file to
#   ~/.local/share/bash-completion/completions/focusradio
# (the filename there must match the command name), or `source` it
# from ~/.bashrc.

_focusradio() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local subcommands="play stop now list discover fav favs history help"

    if (( COMP_CWORD == 1 )); then
        # first word: a subcommand
        mapfile -t COMPREPLY < <(compgen -W "$subcommands" -- "$cur")
    elif (( COMP_CWORD == 2 )) && [[ "${COMP_WORDS[1]}" == "play" ]]; then
        # `play <station>` — station names come straight from the script,
        # so adding a station to STATIONS shows up here automatically
        mapfile -t COMPREPLY < <(compgen -W "$(focusradio _stations 2>/dev/null)" -- "$cur")
    fi
}
complete -F _focusradio focusradio
