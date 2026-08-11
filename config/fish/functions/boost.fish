# Toggle Intel turbo boost on/off
# Usage: boost on | boost off

function boost --description "Toggle Intel turbo boost on/off"
    switch "$argv[1]"
        case on
            echo 0 | sudo tee /sys/devices/system/cpu/intel_pstate/no_turbo >/dev/null
            echo "🚀 Turbo boost: ON"
        case off
            echo 1 | sudo tee /sys/devices/system/cpu/intel_pstate/no_turbo >/dev/null
            echo "🔋 Turbo boost: OFF"
        case "" status
            set -l val (cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null)
            if test "$val" = "1"
                echo "🔋 Turbo boost: OFF"
            else if test "$val" = "0"
                echo "🚀 Turbo boost: ON"
            else
                echo "⚠️  Could not read turbo boost status"
            end
        case "*"
            echo "Usage: boost [on|off|status]"
            return 1
    end
end
