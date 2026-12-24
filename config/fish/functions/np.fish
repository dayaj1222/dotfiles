function np -d "Create a new CSES problem file from template and open in Neovim"

    # Require a problem name argument
    if test -z "$argv[1]"
        echo "Usage: np <problem-name>"
        echo "  Example: np two_pointer"
        return 1
    end

    set -l TEMPLATE "$HOME/Development/learning/cses/templete.cpp"
    set -l outfile "$argv[1].cpp"

    # Don't overwrite an existing file
    if test -e "$outfile"
        echo "File already exists: $outfile"
        return 1
    end

    # Make sure the template exists
    if not test -e "$TEMPLATE"
        echo "Template not found: $TEMPLATE"
        return 1
    end

    cp "$TEMPLATE" "$outfile"
    nvim "$outfile"

end
