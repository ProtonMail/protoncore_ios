#!/bin/bash

SENTRY_BASE_URL="https://github.com/getsentry/sentry-cocoa/releases/download/9.19.0"
SENTRY_ASSETS=(
    Sentry
    Sentry-Dynamic
    Sentry-Dynamic-WithARM64e
    Sentry-WithoutUIKitOrAppKit
    Sentry-WithoutUIKitOrAppKit-WithARM64e
    SentryObjC-Dynamic
)
CURL_REPORT='%{url_effective} http=%{http_code} version=%{http_version} size=%{size_download} time=%{time_total}s ip=%{remote_ip} exit=%{exitcode} error=%{errormsg}\n'

asset_url() {
    echo "$SENTRY_BASE_URL/$1.xcframework.zip"
}

run_parallel_curls() {
    local label=$1
    shift
    echo "=== $label"
    for asset in "${SENTRY_ASSETS[@]}"; do
        curl -sSL -o /dev/null --max-time 180 -w "$label $CURL_REPORT" "$@" "$(asset_url "$asset")" &
    done
    wait
}

run_multiplexed_curl() {
    local label=$1
    shift
    local transfers=()
    for asset in "${SENTRY_ASSETS[@]}"; do
        transfers+=(-o /dev/null "$(asset_url "$asset")")
    done
    echo "=== $label"
    curl -sSL -Z --parallel-immediate --max-time 180 -w "$label $CURL_REPORT" "$@" "${transfers[@]}"
}

run_urlsession_downloads() {
    local mode=$1
    local script_path="${TMPDIR:-/tmp}/urlsession_downloads_$$.swift"
    cat > "$script_path" <<'SWIFT'
import Foundation

final class MetricsDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        let lastTransaction = metrics.transactionMetrics.last
        let protocolName = lastTransaction?.networkProtocolName ?? "unknown"
        let remoteAddress = lastTransaction?.remoteAddress ?? "unknown"
        let reusedConnection = lastTransaction?.isReusedConnection ?? false
        let usedProxy = lastTransaction?.isProxyConnection ?? false
        print("metrics \(task.originalRequest?.url?.lastPathComponent ?? "?") protocol=\(protocolName) remote=\(remoteAddress) reused=\(reusedConnection) proxy=\(usedProxy)")
    }
}

let mode = CommandLine.arguments[1]
let assetNames = Array(CommandLine.arguments.dropFirst(3))
let baseURL = CommandLine.arguments[2]
let configuration = URLSessionConfiguration.ephemeral
configuration.timeoutIntervalForResource = 180

if mode == "proxy",
   let rawProxy = ProcessInfo.processInfo.environment["https_proxy"],
   let proxyComponents = URLComponents(string: rawProxy),
   let proxyHost = proxyComponents.host,
   let proxyPort = proxyComponents.port {
    configuration.connectionProxyDictionary = [
        "HTTPEnable": true, "HTTPProxy": proxyHost, "HTTPPort": proxyPort,
        "HTTPSEnable": true, "HTTPSProxy": proxyHost, "HTTPSPort": proxyPort,
    ]
}

let session = URLSession(configuration: configuration, delegate: MetricsDelegate(), delegateQueue: nil)
let group = DispatchGroup()
let start = Date()

for assetName in assetNames {
    let url = URL(string: "\(baseURL)/\(assetName).xcframework.zip")!
    group.enter()
    session.downloadTask(with: url) { location, response, error in
        let elapsed = String(format: "%.1f", Date().timeIntervalSince(start))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        var size = 0
        if let location {
            size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? Int) ?? 0
            try? FileManager.default.removeItem(at: location)
        }
        let errorDescription = error.map { "\(($0 as NSError).domain) \(($0 as NSError).code) \($0.localizedDescription)" } ?? "none"
        print("urlsession-\(mode) \(assetName) status=\(status) size=\(size) time=\(elapsed)s error=\(errorDescription)")
        group.leave()
    }.resume()
}

group.wait()
SWIFT
    echo "=== urlsession $mode"
    xcrun swift "$script_path" "$mode" "$SENTRY_BASE_URL" "${SENTRY_ASSETS[@]}"
    rm -f "$script_path"
}

echo "=== ipv6 connectivity"
curl -6 -sS -o /dev/null --noproxy '*' --max-time 15 -w "ipv6 $CURL_REPORT" "$(asset_url Sentry)" -r 0-1023

echo "=== direct single rate-limited"
curl -sSL -o /dev/null --noproxy '*' --limit-rate 1M --max-time 180 -w "direct-slow $CURL_REPORT" "$(asset_url Sentry)"

run_parallel_curls direct-parallel-http1 --noproxy '*' --http1.1
run_multiplexed_curl direct-multiplexed-http2 --noproxy '*' --http2
run_parallel_curls proxy-parallel
run_urlsession_downloads direct
run_urlsession_downloads proxy

exit 0
