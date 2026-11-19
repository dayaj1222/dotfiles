# Toggle Intel turbo boost on/off, and move the platform profile with it
# Usage: boost on | boost off | boost status
#
#   boost off  -> no_turbo=1 + platform_profile=balanced
#   boost on   -> no_turbo=0 + platform_profile=performance
#
# platform_profile is the same knob TLP sets from PLATFORM_PROFILE_ON_AC /
# PLATFORM_PROFILE_ON_BAT, so a TLP event (AC plug/unplug, resume) can put it
# back. If that gets annoying, set PLATFORM_PROFILE_ON_AC=balanced in
# /etc/tlp.conf and let this function own the profile.

function __boost_profile --argument-names want
    set -l path /sys/firmware/acpi/platform_profile
    # Existence only: the file is root-owned, so `test -w` is always false for
    # the user and would silently skip the sudo write below.
    if not test -e $path
        return 0
    end
    set -l cur (cat $path 2>/dev/null)
    if test "$cur" = "$want"
        return 0
    end
    if echo $want | sudo tee $path >/dev/null 2>&1
        echo "Platform profile: $cur -> $want"
    else
        echo "   warning: could not set platform profile to $want" >&2
        return 1
    end
end

function boost --description "Toggle Intel turbo boost on/off (with platform profile)"
    set -l turbo /sys/devices/system/cpu/intel_pstate/no_turbo
    switch "$argv[1]"
        case on
            echo 0 | sudo tee $turbo >/dev/null
            echo "Turbo boost:      ON"
            __boost_profile performance
        case off
            echo 1 | sudo tee $turbo >/dev/null
            echo "Turbo boost:      OFF"
            __boost_profile balanced
        case "" status
            set -l val (cat $turbo 2>/dev/null)
            if test "$val" = "1"
                echo "Turbo boost:      OFF"
            else if test "$val" = "0"
                echo "Turbo boost:      ON"
            else
                echo "warning: could not read turbo boost status"
            end
            set -l prof (cat /sys/firmware/acpi/platform_profile 2>/dev/null)
            test -n "$prof"; and echo "Platform profile: $prof"
        case "*"
            echo "Usage: boost [on|off|status]"
            return 1
    end
end
