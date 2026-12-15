"""The sh script of the include path validation. Private: it may change in any release."""

VALIDATE_INCLUDE_PATHS = """
LC_ALL=C
output=$1
tab='\t'
set -f

escape() {
    escaped=''
    rest=$1
    while :; do
        case $rest in
            *[!A-Za-z0-9]*)
                head=${rest%%[!A-Za-z0-9]*}
                rest=${rest#"$head"}
                character=${rest%"${rest#?}"}
                rest=${rest#?}
                case $character in
                    _) code=_u ;;
                    /) code=_s ;;
                    .) code=_d ;;
                    -) code=_h ;;
                    +) code=_p ;;
                    ~) code=_t ;;
                    *)
                        byte=$(printf '%d' "'$character")
                        code=_x$(((byte + 256) % 256))x
                        ;;
                esac
                escaped=$escaped$head$code
                ;;
            *)
                escaped=$escaped$rest
                break
                ;;
        esac
    done
}

check() {
    eval "previous=\\${seen_$2-}"
    if [ -z "$previous" ]; then
        eval "seen_$2=\\$source\\$tab\\$owner"
        return
    fi
    previous_source=${previous%%"$tab"*}
    if [ "$previous_source" != "$source" ]; then
        printf 'include path %s names %s of %s and %s of %s, under two include roots. thrift uses the first -I that has it, so give the files different paths under their include roots.\\n' "$1" "$previous_source" "${previous#*"$tab"}" "$source" "$owner" >&2
        status=1
    fi
}

check_source() {
    escape "$source"
    escaped_source=$escaped
    if [ -n "$repository_root" ]; then
        check "$source" "$escaped_source"
    fi
    directory=$source
    escaped_directory=$escaped_source
    while :; do
        case $directory in
            */*) ;;
            *) break ;;
        esac
        directory=${directory%/*}
        escaped_directory=${escaped_directory%_s*}
        eval "is_root=\\${root_$escaped_directory-}"
        if [ -n "$is_root" ]; then
            check "${source#"$directory"/}" "${escaped_source#"$escaped_directory"_s}"
        fi
    done
}

repository_root=''
status=0
state=roots
while IFS= read -r line; do
    case $state in
        roots)
            if [ "$line" = --sources ]; then
                state=source
            elif [ "$line" = . ]; then
                repository_root=1
            else
                escape "$line"
                eval "root_$escaped=1"
            fi
            continue
            ;;
        source)
            source=$line
            state=owner
            continue
            ;;
    esac
    owner=$line
    state=source
    check_source
done < "$2"
if [ "$state" != source ]; then
    printf '%s is not a parameter file of include roots, --sources and source and owner pairs\\n' "$2" >&2
    exit 1
fi
if [ "$status" -ne 0 ]; then
    exit 1
fi
: > "$output"
"""
