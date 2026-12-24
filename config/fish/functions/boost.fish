# Toggle Intel turbo boost. Shortcut for `thermal boost` (~/.dotfiles/scripts/thermal).
# Usage: boost on | boost off | boost status
function boost --description "Toggle Intel turbo boost on/off"
    switch "$argv[1]"
        case "" status
            thermal boost
        case on off
            thermal boost $argv[1]
        case "*"
            echo "Usage: boost [on|off|status]"
            return 1
    end
end
