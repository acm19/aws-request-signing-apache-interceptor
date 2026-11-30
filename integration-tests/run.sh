#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# AWS_EMULATOR_RUNTIME=docker (default) runs the emulator in a container.
# AWS_EMULATOR_RUNTIME=native runs the same pinned version from its Debian
# package directly on Linux, which avoids building a large image in CI.
runtime=${AWS_EMULATOR_RUNTIME:-docker}
version=$(sed -n 's/^ARG EMULATOR_VERSION=//p' integration-tests/Dockerfile)
if [[ -z "$version" ]]; then
    echo "EMULATOR_VERSION not found in integration-tests/Dockerfile" >&2
    exit 1
fi

case "$runtime" in
    docker)
        case "$(docker info --format '{{.Architecture}}')" in
            amd64|x86_64) architecture=x86_64 ;;
            arm64|aarch64) architecture=aarch64 ;;
            *) echo "Unsupported Docker architecture" >&2; exit 1 ;;
        esac
        docker build --build-arg "EMULATOR_ARCH=$architecture" \
            -t aws-request-signing-emulator integration-tests
        ;;
    native)
        case "$(uname -s)/$(uname -m)" in
            Linux/x86_64) architecture=amd64 ;;
            Linux/aarch64) architecture=arm64 ;;
            *) echo "Native AWS Emulator requires Linux on x86-64 or Arm" >&2; exit 1 ;;
        esac
        ;;
    *)
        echo "AWS_EMULATOR_RUNTIME must be docker or native" >&2
        exit 1
        ;;
esac

runtime_dir=$(mktemp -d "${TMPDIR:-/tmp}/aws-signing-emulator.XXXXXX")
container=
emulator_pid=
cleanup() {
    status=$?
    if [[ -n "$container" ]]; then
        if [[ "$status" -ne 0 ]]; then
            docker logs "$container" >&2 || true
        fi
        docker stop "$container" >/dev/null || true
    fi
    if [[ -n "$emulator_pid" ]]; then
        kill "$emulator_pid" 2>/dev/null || true
        wait "$emulator_pid" 2>/dev/null || true
        if [[ "$status" -ne 0 ]]; then
            cat "$runtime_dir/emulator.log" >&2 || true
        fi
    fi
    rm -rf "$runtime_dir"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

endpoint=
emulator_dir=$runtime_dir
if [[ "$runtime" == docker ]]; then
    container=$(docker run --detach --rm --memory=2g --memory-swap=2g \
        -p 127.0.0.1::9297 aws-request-signing-emulator)
    endpoint="https://$(docker port "$container" 9297/tcp)"
else
    curl --silent --show-error --fail --location -o "$runtime_dir/aws-emulator.deb" \
        "https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/aws-emulator_${version}-1_${architecture}.deb"
    dpkg-deb -x "$runtime_dir/aws-emulator.deb" "$runtime_dir/package"
    rm "$runtime_dir/aws-emulator.deb"
    mkdir "$runtime_dir/home"
    HOME="$runtime_dir/home" "$runtime_dir/package/opt/aws-emulator/bin/aws-emulator" \
        -b 127.0.0.1 -p 0 --auth on --telemetry off --idle-timeout 600 \
        >"$runtime_dir/emulator.log" 2>&1 &
    emulator_pid=$!
fi

ready=false
for ((attempt=0; attempt<60; attempt++)); do
    if [[ "$runtime" == docker ]]; then
        if [[ "$(docker inspect --format '{{.State.Running}}' "$container")" != true ]]; then
            break
        fi
        if docker exec "$container" test -f /home/emulator/.aws/emulator/9297/config; then
            docker cp "$container:/home/emulator/.aws/emulator/9297/emulator_credentials" \
                "$runtime_dir/emulator_credentials"
            docker cp "$container:/home/emulator/.aws/emulator/9297/ca.pem" "$runtime_dir/ca.pem"
        fi
    else
        if ! kill -0 "$emulator_pid" 2>/dev/null; then
            break
        fi
        for config in "$runtime_dir"/home/.aws/emulator/*/config; do
            if [[ -f "$config" ]]; then
                emulator_dir=$(dirname "$config")
                endpoint=$(sed -n 's/^endpoint_url = //p' "$config")
            fi
        done
    fi
    if [[ -n "$endpoint" && -f "$emulator_dir/ca.pem" && -f "$emulator_dir/emulator_credentials" ]] \
        && curl --silent --fail --max-time 2 --cacert "$emulator_dir/ca.pem" \
            "$endpoint/__admin/health" >/dev/null; then
        ready=true
        break
    fi
    sleep 1
done

if [[ "$ready" != true ]]; then
    echo "AWS Emulator did not become ready" >&2
    exit 1
fi

mvn --batch-mode -Pintegration-tests verify \
    "-Daws.emulator.endpoint=$endpoint" "-Daws.emulator.directory=$emulator_dir" "$@"
