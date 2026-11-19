# Extract compressed files — supports most archive/compression formats.
# Usage:
#   extract <file> [files...]   extract into current dir
#   extract -C DIR <file>       extract into DIR
#   extract -l <file>           list contents instead of extracting
#   extract -v <file>           verbose
#   extract -h                  help
#
# Falls back through alternative tools when the preferred one is missing.

function extract --description "Extract (almost) any archive/compression format"

    # ── parse flags ─────────────────────────────────────────
    set -l list_only 0
    set -l verbose 0
    set -l dest ""
    set -l files
    set -l i 1
    while test $i -le (count $argv)
        switch "$argv[$i]"
            case -l --list
                set list_only 1
            case -v --verbose
                set verbose 1
            case -C --directory
                set i (math $i + 1)
                test $i -le (count $argv); and set dest $argv[$i]
            case -h --help
                echo "Usage: extract [-l] [-v] [-C DIR] <file>..."
                echo "  -l, --list       list contents (no extraction)"
                echo "  -v, --verbose    verbose output"
                echo "  -C, --directory  extract into DIR"
                echo
                echo "Formats: tar.{gz,bz2,xz,zst,lz4,lz,lzma}, tar, zip (+jar/apk/odt/docx/…),"
                echo "         7z, rar, gz, bz2, xz, zst, lz4, lzma, lzo, br, Z, cpio, ar/deb,"
                echo "         cab, rpm, iso/img — plus a magic-byte fallback."
                return 0
            case '-*'
                echo "extract: unknown option $argv[$i]" >&2
                return 2
            case '*'
                set -a files $argv[$i]
        end
        set i (math $i + 1)
    end

    if test (count $files) -eq 0
        echo "Usage: extract [-l] [-v] [-C DIR] <file>..." >&2
        return 2
    end

    # Default destination is the current directory; create an explicit one.
    if test -z "$dest"
        set dest "."
    else
        command mkdir -p $dest; or begin
            echo "extract: cannot create destination: $dest" >&2
            return 1
        end
    end

    # ── helpers (explicit args; nested scope has no outer locals) ──
    function __ext_have --argument-names cmd
        command -v $cmd >/dev/null 2>&1
    end

    # Run a command in the destination dir. Args after the dir are the command.
    # Returns the command's exit status.
    function __ext_in --argument-names d
        set -l cmd $argv[2..-1]
        builtin cd $d; or return 1
        command $cmd
    end

    # Decompress a single-file stream into $dest, using the archive's basename
    # minus one extension. $1 = decompressor command (reads stdin -> stdout),
    # $2 = source file, $3 = destination dir, $4 = output basename.
    function __ext_stream --argument-names decomp src dir out
        command mkdir -p $dir
        command sh -c "$decomp < '$src' > '$dir/$out'"
    end

    # ── main loop ───────────────────────────────────────────
    set -l rc 0
    for f in $files
        if not test -e $f
            echo "extract: no such file: $f" >&2
            set rc 1
            continue
        end

        set -l name (basename $f)
        set -l lower (string lower -- $name)
        set -l abs (realpath $f)
        set -l verbose_args
        test $verbose -eq 1; and set verbose_args -v
        set -l did 0

        # tar family ----------------------------------------------------
        switch "$lower"
            case '*.tar.gz' '*.tgz'
                if test $list_only -eq 1
                    tar -t $verbose_args -z -f $abs
                else
                    __ext_in $dest tar -x $verbose_args -z -f $abs
                end
                set did 1
            case '*.tar.bz2' '*.tbz2' '*.tbz'
                if test $list_only -eq 1
                    tar -t $verbose_args -j -f $abs
                else
                    __ext_in $dest tar -x $verbose_args -j -f $abs
                end
                set did 1
            case '*.tar.xz' '*.txz'
                if test $list_only -eq 1
                    tar -t $verbose_args -J -f $abs
                else
                    __ext_in $dest tar -x $verbose_args -J -f $abs
                end
                set did 1
            case '*.tar.zst' '*.tzst' '*.tar.zstd'
                if test $list_only -eq 1
                    tar -t $verbose_args --zstd -f $abs
                else
                    __ext_in $dest tar -x $verbose_args --zstd -f $abs
                end
                set did 1
            case '*.tar.lz4'
                if test $list_only -eq 1
                    lz4 -dc $abs | tar -t $verbose_args -f -
                else
                    __ext_in $dest sh -c "lz4 -dc '$abs' | tar -x $verbose_args -f -"
                end
                set did 1
            case '*.tar.lz' '*.tar.lzma'
                if test $list_only -eq 1
                    tar -t $verbose_args --lzma -f $abs
                else
                    __ext_in $dest tar -x $verbose_args --lzma -f $abs
                end
                set did 1
            case '*.tar'
                if test $list_only -eq 1
                    tar -t $verbose_args -f $abs
                else
                    __ext_in $dest tar -x $verbose_args -f $abs
                end
                set did 1
        end
        test $did -eq 1; and continue

        # zip family ----------------------------------------------------
        switch "$lower"
            case '*.zip' '*.zipx' '*.jar' '*.war' '*.ear' '*.apk' '*.ipa' '*.cbz' '*.xpi' '*.epub' '*.whl' '*.odt' '*.ods' '*.odp' '*.docx' '*.xlsx' '*.pptx'
                if __ext_have unzip
                    if test $list_only -eq 1
                        unzip -l $f
                    else
                        unzip -o $f -d $dest
                    end
                    set did 1
                else if __ext_have 7z
                    if test $list_only -eq 1
                        7z l $f
                    else
                        7z x -o$dest -y $f
                    end
                    set did 1
                end
        end
        test $did -eq 1; and continue

        # 7z ------------------------------------------------------------
        switch "$lower"
            case '*.7z' '*.7zip'
                if __ext_have 7z
                    if test $list_only -eq 1
                        7z l $f
                    else
                        __ext_in $dest 7z x -y $f
                    end
                    set did 1
                else if __ext_have 7za
                    if test $list_only -eq 1
                        7za l $f
                    else
                        __ext_in $dest 7za x -y $f
                    end
                    set did 1
                end
        end
        test $did -eq 1; and continue

        # rar -----------------------------------------------------------
        switch "$lower"
            case '*.rar'
                if __ext_have unrar
                    if test $list_only -eq 1
                        unrar l $f
                    else
                        unrar x -o+ $f $dest/
                    end
                    set did 1
                else if __ext_have 7z
                    if test $list_only -eq 1
                        7z l $f
                    else
                        __ext_in $dest 7z x -y $f
                    end
                    set did 1
                else if __ext_have bsdtar
                    if test $list_only -eq 1
                        bsdtar -tf $f
                    else
                        bsdtar -xf $f -C $dest
                    end
                    set did 1
                end
        end
        test $did -eq 1; and continue

        # single-file compressors --------------------------------------
        switch "$lower"
            case '*.gz' '*.z'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.(gz|z)$' '' $name))
                else
                    __ext_stream "gzip -dc" $abs $dest (basename (string replace -r '\.(gz|z)$' '' $name))
                end
                set did 1
            case '*.bz2' '*.bz'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.(bz2|bz)$' '' $name))
                else
                    __ext_stream "bzip2 -dc" $abs $dest (basename (string replace -r '\.(bz2|bz)$' '' $name))
                end
                set did 1
            case '*.xz'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.xz$' '' $name))
                else
                    __ext_stream "xz -dc" $abs $dest (basename (string replace -r '\.xz$' '' $name))
                end
                set did 1
            case '*.zst' '*.zstd'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.(zst|zstd)$' '' $name))
                else
                    __ext_stream "zstd -dc" $abs $dest (basename (string replace -r '\.(zst|zstd)$' '' $name))
                end
                set did 1
            case '*.lz4'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.lz4$' '' $name))
                else
                    __ext_stream "lz4 -dc" $abs $dest (basename (string replace -r '\.lz4$' '' $name))
                end
                set did 1
            case '*.lzma'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.lzma$' '' $name))
                else
                    __ext_stream "xz --format=lzma -dc" $abs $dest (basename (string replace -r '\.lzma$' '' $name))
                end
                set did 1
            case '*.lzo' '*.lzop'
                if __ext_have lzop
                    __ext_stream "lzop -dc" $abs $dest (basename (string replace -r '\.(lzo|lzop)$' '' $name))
                    set did 1
                end
            case '*.br'
                if __ext_have brotli
                    if test $list_only -eq 1
                        echo (basename (string replace -r '\.br$' '' $name))
                    else
                        __ext_stream "brotli -dc" $abs $dest (basename (string replace -r '\.br$' '' $name))
                    end
                    set did 1
                end
            case '*.z' '*.compress'
                if test $list_only -eq 1
                    echo (basename (string replace -r '\.(z|compress)$' '' $name))
                else
                    __ext_stream "uncompress -c" $abs $dest (basename (string replace -r '\.(z|compress)$' '' $name))
                end
                set did 1
        end
        test $did -eq 1; and continue

        # containers ----------------------------------------------------
        switch "$lower"
            case '*.cpio'
                if test $list_only -eq 1
                    cpio -it < $f
                else
                    __ext_in $dest sh -c "cpio -idmv < '$abs'"
                end
                set did 1
            case '*.ar' '*.deb'
                if test $list_only -eq 1
                    ar t $f
                else
                    __ext_in $dest ar x $abs
                end
                set did 1
            case '*.cab'
                if __ext_have cabextract
                    if test $list_only -eq 1
                        cabextract -l $f
                    else
                        cabextract -d $dest $f
                    end
                    set did 1
                else if __ext_have 7z
                    if test $list_only -eq 1
                        7z l $f
                    else
                        __ext_in $dest 7z x -y $f
                    end
                    set did 1
                end
            case '*.rpm'
                if __ext_have rpm2cpio
                    if test $list_only -eq 1
                        rpm2cpio $f | cpio -it
                    else
                        __ext_in $dest sh -c "rpm2cpio '$abs' | cpio -idmv"
                    end
                    set did 1
                end
            case '*.iso' '*.img'
                if __ext_have 7z
                    if test $list_only -eq 1
                        7z l $f
                    else
                        __ext_in $dest 7z x -y $f
                    end
                    set did 1
                end
            case '*.zpaq'
                if __ext_have zpaq
                    __ext_in $dest zpaq x $abs
                    set did 1
                end
        end
        test $did -eq 1; and continue

        # magic-byte fallback for unknown extensions -------------------
        if __ext_have file
            set -l kind (file -b --mime-type $f)
            switch "$kind"
                case 'application/gzip' 'application/x-gzip'
                    if tar -tzf $abs >/dev/null 2>&1
                        __ext_in $dest tar -xzf $abs
                    else
                        __ext_stream "gzip -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    end
                    set did 1
                case 'application/x-bzip2'
                    if tar -tjf $abs >/dev/null 2>&1
                        __ext_in $dest tar -xjf $abs
                    else
                        __ext_stream "bzip2 -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    end
                    set did 1
                case 'application/x-xz'
                    if tar -tJf $abs >/dev/null 2>&1
                        __ext_in $dest tar -xJf $abs
                    else
                        __ext_stream "xz -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    end
                    set did 1
                case 'application/zstd'
                    if tar --zstd -tf $abs >/dev/null 2>&1
                        __ext_in $dest tar --zstd -xf $abs
                    else
                        __ext_stream "zstd -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    end
                    set did 1
                case 'application/zip'
                    unzip -o $f -d $dest
                    set did 1
                case 'application/x-7z-compressed'
                    if __ext_have 7z
                        __ext_in $dest 7z x -y $f
                        set did 1
                    end
                case 'application/x-rar' 'application/vnd.rar'
                    if __ext_have unrar
                        unrar x -o+ $f $dest/
                        set did 1
                    else if __ext_have 7z
                        __ext_in $dest 7z x -y $f
                        set did 1
                    end
                case 'application/x-tar'
                    __ext_in $dest tar xf $abs
                    set did 1
                case 'application/x-compress'
                    __ext_stream "uncompress -c" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    set did 1
                case 'application/x-lz4'
                    __ext_stream "lz4 -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    set did 1
                case 'application/x-lzma'
                    __ext_stream "xz --format=lzma -dc" $abs $dest (basename (string replace -r '\.[^.]*$' '' $name))
                    set did 1
            end
        end
        test $did -eq 1; and continue

        echo "extract: unsupported or unrecognized format: $f" >&2
        set rc 1
    end

    return $rc
end
