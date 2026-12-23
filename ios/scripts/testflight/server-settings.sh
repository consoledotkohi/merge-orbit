# Shared by the local TestFlight script and the Xcode Cloud post-clone script.
configure_sandbox_server() {
    local scheme=$1

    if [[ -n ${MERGE_ORBIT_PROD_SERVER_URL:-} || -n ${MERGE_ORBIT_SERVER_URL:-} ]]; then
        printf '%s\n' 'Direct server settings are unsupported.' >&2
        return 1
    fi
    unset sandbox_server_url
    sandbox_server_url=${MERGE_ORBIT_SANDBOX_SERVER_URL:-}
    unset MERGE_ORBIT_SANDBOX_SERVER_URL
    unset MERGE_ORBIT_PROD_SERVER_URL MERGE_ORBIT_SERVER_URL
    [[ -n $sandbox_server_url ]] || return 0
    if [[ $scheme != MergeOrbitSandbox ]]; then
        printf '%s\n' 'A Sandbox server requires the MergeOrbitSandbox scheme.' >&2
        return 1
    fi

    if ! valid_sandbox_origin "$sandbox_server_url"; then
        printf '%s\n' 'Invalid Sandbox server HTTPS origin.' >&2
        return 1
    fi
}

valid_sandbox_origin() {
    local LC_ALL=C origin=$1 authority host port label
    local -a labels

    # Accept only an HTTPS origin with a DNS name and an optional decimal port.
    [[ $origin =~ ^https://[a-zA-Z0-9.-]+(:[1-9][0-9]{0,4})?$ ]] || return 1
    authority=${origin#https://}
    host=${authority%%:*}
    port=${authority#"$host"}
    [[ -z $port || ${port#:} -le 65535 ]] || return 1
    [[ ${#host} -le 253 && $host == *.* && $host != *. ]] || return 1
    [[ ${host##*.} =~ ^[a-zA-Z][a-zA-Z0-9-]*[a-zA-Z0-9]$ ]] || return 1
    IFS=. read -r -a labels < <(printf '%s\n' "$host")
    for label in "${labels[@]}"; do
        [[ -n $label && ${#label} -le 63 && $label != -* && $label != *- ]] || return 1
    done
    host=$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')
    case ".$host." in
        *.localhost.*|*.local.*|*.localdomain.*|*.internal.*|*.intranet.*|\
        *.lan.*|*.home.*|*.corp.*|*.private.*|*.arpa.|*.onion.|*.alt.|*.invalid.|*.test.) return 1 ;;
    esac
}

generate_server_project() (
    if [[ -z $sandbox_server_url ]]; then
        xcodegen generate "$@"
        return
    fi

    umask 077
    local scratch overlay
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/merge-orbit-settings.XXXXXXXX") || return 1
    overlay="$scratch/project.yml"
    trap 'rm -f "$overlay"; rmdir "$scratch"' EXIT
    # The origin allowlist excludes YAML and Xcode interpolation characters.
    printf '%s\n' 'include:' '  - project.yml' 'targets:' '  MergeOrbitSandbox:' '    settings:' '      base:' \
        "        MERGE_ORBIT_SANDBOX_SERVER_URL: \"$sandbox_server_url\"" > "$overlay" || return 1
    if ! xcodegen generate --spec "$overlay" --project-root "$PWD" --project "$PWD" "$@" >/dev/null 2>&1; then
        printf '%s\n' 'XcodeGen failed to generate the Sandbox project.' >&2
        return 1
    fi
)
