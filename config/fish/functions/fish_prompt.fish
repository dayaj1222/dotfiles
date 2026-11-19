function fish_prompt
    set -l last_status $status
    # ANSI palette: 34 = slot 4 (blue), 32 = slot 2 (green), 31 = slot 1 (red)
    printf '\e[34m%s\e[0m ' (prompt_pwd)
    if test $last_status -eq 0
        printf '\e[32m❯\e[0m '
    else
        printf '\e[31m❯\e[0m '
    end
end
