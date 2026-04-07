/*
 * Copyright 2025 LiveKit, Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 */

package io.livekit.plugin

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import java.util.concurrent.ConcurrentHashMap

internal object LiveKitCustomAudioRegistry {
  private val injectors = ConcurrentHashMap<String, CustomAudioPcmInjector>()
  private var activeCount: Int = 0

  fun register(trackId: String, injector: CustomAudioPcmInjector, plugin: FlutterWebRTCPlugin) {
    injectors[trackId] = injector
    plugin.getAudioProcessingController().capturePostProcessing.addProcessor(injector)
    if (activeCount == 0) {
      FlutterWebRtcBridge.audioDeviceModule(plugin).setMicrophoneMute(true)
    }
    activeCount++
  }

  fun unregister(trackId: String, plugin: FlutterWebRTCPlugin) {
    val inj = injectors.remove(trackId) ?: return
    plugin.getAudioProcessingController().capturePostProcessing.removeProcessor(inj)
    inj.clear()
    activeCount = (activeCount - 1).coerceAtLeast(0)
    if (activeCount == 0) {
      FlutterWebRtcBridge.audioDeviceModule(plugin).setMicrophoneMute(false)
    }
  }

  fun push(trackId: String, data: ByteArray) {
    injectors[trackId]?.pushPcmInt16Le(data)
  }

  fun clearAll(plugin: FlutterWebRTCPlugin) {
    for (id in injectors.keys.toList()) {
      unregister(id, plugin)
    }
  }
}
