/*
 * Copyright 2025 LiveKit, Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 */

package io.livekit.plugin

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.LocalTrack
import com.cloudwebrtc.webrtc.MethodCallHandlerImpl
import com.cloudwebrtc.webrtc.StateProvider
import org.webrtc.MediaStream
import org.webrtc.PeerConnectionFactory

/**
 * Accesses flutter_webrtc's [MethodCallHandlerImpl] via reflection (field is private on
 * [FlutterWebRTCPlugin] in 1.3.x).
 */
internal object FlutterWebRtcBridge {

  private fun methodCallHandler(plugin: FlutterWebRTCPlugin): MethodCallHandlerImpl {
    val f = FlutterWebRTCPlugin::class.java.getDeclaredField("methodCallHandler")
    f.isAccessible = true
    @Suppress("UNCHECKED_CAST")
    return f.get(plugin) as MethodCallHandlerImpl
  }

  fun peerConnectionFactory(plugin: FlutterWebRTCPlugin): PeerConnectionFactory {
    val handler = methodCallHandler(plugin)
    return (handler as StateProvider).getPeerConnectionFactory()
  }

  @Suppress("UNCHECKED_CAST")
  fun localStreams(plugin: FlutterWebRTCPlugin): MutableMap<String, MediaStream> {
    val handler = methodCallHandler(plugin)
    val field = MethodCallHandlerImpl::class.java.getDeclaredField("localStreams")
    field.isAccessible = true
    return field.get(handler) as MutableMap<String, MediaStream>
  }

  fun putLocalTrack(plugin: FlutterWebRTCPlugin, trackId: String, track: LocalTrack) {
    val handler = methodCallHandler(plugin)
    val m = MethodCallHandlerImpl::class.java.getMethod(
      "putLocalTrack",
      String::class.java,
      LocalTrack::class.java,
    )
    m.invoke(handler, trackId, track)
  }

  fun getNextTrackUUID(plugin: FlutterWebRTCPlugin): String {
    val handler = methodCallHandler(plugin)
    val m = MethodCallHandlerImpl::class.java.getMethod("getNextTrackUUID")
    return m.invoke(handler) as String
  }

  fun audioDeviceModule(plugin: FlutterWebRTCPlugin): org.webrtc.audio.JavaAudioDeviceModule {
    val handler = methodCallHandler(plugin)
    val f = MethodCallHandlerImpl::class.java.getDeclaredField("audioDeviceModule")
    f.isAccessible = true
    return f.get(handler) as org.webrtc.audio.JavaAudioDeviceModule
  }
}
