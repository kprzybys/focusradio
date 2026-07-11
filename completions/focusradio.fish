# fish completion for focusradio
#
# Install: copy or symlink this file to
#   ~/.config/fish/completions/focusradio.fish
# fish loads it automatically.

# no file completions for this command
complete -c focusradio -f

# subcommands (only when no subcommand has been given yet)
complete -c focusradio -n __fish_use_subcommand -a play    -d 'play a station (optionally timed, e.g. 50m)'
complete -c focusradio -n __fish_use_subcommand -a stop    -d 'stop playback'
complete -c focusradio -n __fish_use_subcommand -a now     -d 'show what is playing'
complete -c focusradio -n __fish_use_subcommand -a list     -d 'list available stations'
complete -c focusradio -n __fish_use_subcommand -a discover -d 'search Radio Browser and add stations'
complete -c focusradio -n __fish_use_subcommand -a fav      -d 'save the current track to favorites'
complete -c focusradio -n __fish_use_subcommand -a favs    -d 'show favorites'
complete -c focusradio -n __fish_use_subcommand -a history -d 'last n scrobbled tracks'
complete -c focusradio -n __fish_use_subcommand -a help    -d 'show usage'

# station names right after `play` — pulled from the script, stays in sync
complete -c focusradio -n '__fish_seen_subcommand_from play' -a '(focusradio _stations)' -d station
