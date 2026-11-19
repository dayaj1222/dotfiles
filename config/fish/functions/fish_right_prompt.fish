function fish_right_prompt
    set -l branch (git branch --show-current 2>/dev/null)
    test -z "$branch"; and return
    # ANSI palette: 35 = slot 5 (magenta), 33 = slot 3 (yellow)
    printf '\e[35m%s\e[0m' $branch
    if test -n "$(git status --porcelain 2>/dev/null)"
        printf ' \e[33m✱\e[0m'
    end
end
