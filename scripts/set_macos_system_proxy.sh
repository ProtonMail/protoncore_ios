#!/bin/bash

set -e

if [ -z "$https_proxy" ]; then
    echo "https_proxy is not set, leaving the system proxy untouched"
    exit 0
fi

if ! sudo -n true 2>/dev/null; then
    echo "passwordless sudo is not available, cannot set the system proxy"
    exit 0
fi

PROXY_HOST_PORT=${https_proxy#*://}
PROXY_HOST_PORT=${PROXY_HOST_PORT##*@}
PROXY_HOST_PORT=${PROXY_HOST_PORT%%/*}
PROXY_HOST=${PROXY_HOST_PORT%:*}
PROXY_PORT=${PROXY_HOST_PORT##*:}

DEFAULT_INTERFACE=$(route -n get default | awk '/interface:/ { print $2 }')
NETWORK_SERVICE=$(networksetup -listallhardwareports | awk -v device="$DEFAULT_INTERFACE" '/^Hardware Port:/ { sub(/^Hardware Port: /, ""); port = $0 } $0 == "Device: " device { print port; exit }')

BYPASS_DOMAINS=()
IFS=',' read -ra NO_PROXY_ENTRIES <<< "${no_proxy:-}"
for entry in "${NO_PROXY_ENTRIES[@]}"; do
    entry=$(echo "$entry" | tr -d ' ')
    [ -z "$entry" ] && continue
    [[ "$entry" == .* ]] && entry="*$entry"
    BYPASS_DOMAINS+=("$entry")
done

echo "default interface: $DEFAULT_INTERFACE, network service: $NETWORK_SERVICE, proxy: $PROXY_HOST:$PROXY_PORT"
networksetup -listallnetworkservices

sudo networksetup -setwebproxy "$NETWORK_SERVICE" "$PROXY_HOST" "$PROXY_PORT"
sudo networksetup -setsecurewebproxy "$NETWORK_SERVICE" "$PROXY_HOST" "$PROXY_PORT"
if [ ${#BYPASS_DOMAINS[@]} -gt 0 ]; then
    sudo networksetup -setproxybypassdomains "$NETWORK_SERVICE" "${BYPASS_DOMAINS[@]}"
fi

scutil --proxy
