/*
 * Copyright 2025 LiveKit, Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 */

import Foundation
import WebRTC
import flutter_webrtc

/// Injects externally supplied 16-bit little-endian PCM into WebRTC capture post-processing.
/// See [CustomAudioPcmInjector] on Android for shared-graph limitations.
@objc
final class CustomAudioPcmInjector: NSObject, ExternalAudioProcessingDelegate {
    private let lock = NSLock()
    private var queue: [Int16] = []
    private let appChannels: Int

    init(appChannels: Int) {
        self.appChannels = max(1, min(appChannels, 2))
        super.init()
    }

    func pushPcmInt16Le(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        data.withUnsafeBytes { raw in
            guard raw.count >= 2 else { return }
            let bound = raw.bindMemory(to: Int16.self)
            let n = raw.count / 2
            for i in 0 ..< n {
                var s = bound[i]
                s = Int16(littleEndian: s)
                queue.append(s)
            }
        }
    }

    func clear() {
        lock.lock()
        queue.removeAll()
        lock.unlock()
    }

    func audioProcessingInitialize(withSampleRate sampleRateHz: Int, channels: Int) {
        // Layout is derived per callback from [RTCAudioBuffer].
    }

    func audioProcessingRelease() {}

    func audioProcessingProcess(_ audioBuffer: RTCAudioBuffer) {
        let frames = Int(audioBuffer.frames)
        let bufChannels = Int(audioBuffer.channels)
        if frames <= 0 || bufChannels <= 0 {
            return
        }
        for frame in 0 ..< frames {
            var frameShorts = [Int16](repeating: 0, count: appChannels)
            lock.lock()
            for c in 0 ..< appChannels {
                frameShorts[c] = queue.isEmpty ? 0 : queue.removeFirst()
            }
            lock.unlock()
            for ch in 0 ..< bufChannels {
                guard let raw = audioBuffer.rawBuffer(forChannel: ch) else { continue }
                let srcIdx = min(ch, appChannels - 1)
                let v = Float(frameShorts[srcIdx]) / 32768.0
                raw.advanced(by: frame).pointee = v
            }
        }
    }
}

#if os(iOS)
enum LiveKitCustomAudioRegistry {
    private static let regLock = NSLock()
    private static var injectors: [String: CustomAudioPcmInjector] = [:]

    static func register(trackId: String, injector: CustomAudioPcmInjector, webrtc: FlutterWebRTCPlugin) {
        regLock.lock()
        defer { regLock.unlock() }
        injectors[trackId] = injector
        webrtc.audioManager?.capturePostProcessingAdapter.addProcessing(injector)
    }

    static func unregister(trackId: String, webrtc: FlutterWebRTCPlugin) {
        regLock.lock()
        defer { regLock.unlock() }
        guard let inj = injectors.removeValue(forKey: trackId) else { return }
        webrtc.audioManager?.capturePostProcessingAdapter.removeProcessing(inj)
        inj.clear()
    }

    static func push(trackId: String, data: Data) {
        regLock.lock()
        let inj = injectors[trackId]
        regLock.unlock()
        inj?.pushPcmInt16Le(data)
    }

    static func clearAll(webrtc: FlutterWebRTCPlugin) {
        regLock.lock()
        let ids = Array(injectors.keys)
        regLock.unlock()
        for id in ids {
            unregister(trackId: id, webrtc: webrtc)
        }
    }
}
#endif
