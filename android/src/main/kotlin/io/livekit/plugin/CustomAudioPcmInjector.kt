/*
 * Copyright 2025 LiveKit, Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 */

package io.livekit.plugin

import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.ArrayDeque

/**
 * Injects externally supplied 16-bit little-endian PCM into WebRTC's capture post-processing
 * pipeline (replacing microphone samples). Uses the same [AudioProcessingAdapter] hook as
 * flutter_webrtc's [com.cloudwebrtc.webrtc.audio.AudioProcessingController].
 *
 * Note: The shared WebRTC audio graph applies one capture stream to all local [org.webrtc.AudioTrack]
 * instances from this factory. Do not publish a microphone track and a custom PCM track at the
 * same time unless you accept identical audio on both.
 */
class CustomAudioPcmInjector(
  private val appChannels: Int,
) : AudioProcessingAdapter.ExternalAudioFrameProcessing {

  private val lock = Any()
  private val queue = ArrayDeque<Short>()

  private fun dequeueShort(): Short {
    synchronized(lock) {
      return if (queue.isEmpty()) 0 else queue.removeFirst()
    }
  }

  fun pushPcmInt16Le(data: ByteArray) {
    synchronized(lock) {
      var i = 0
      while (i + 1 < data.size) {
        val lo = data[i].toInt() and 0xff
        val hi = data[i + 1].toInt() and 0xff
        val s = (hi shl 8 or lo).toShort()
        queue.addLast(s)
        i += 2
      }
    }
  }

  fun clear() {
    synchronized(lock) {
      queue.clear()
    }
  }

  override fun initialize(sampleRateHz: Int, numChannels: Int) {
    // Channel layout is derived from buffer size in [process].
  }

  override fun reset(newRate: Int) {
    clear()
  }

  override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
    if (numFrames <= 0) {
      return
    }
    val bb = buffer.duplicate()
    bb.order(ByteOrder.nativeOrder())
    val fb = bb.asFloatBuffer()
    val total = fb.remaining()
    if (total == 0) {
      return
    }
    val floatsPerFrame = total / numFrames
    if (floatsPerFrame <= 0) {
      return
    }
    val srcCh = appChannels.coerceAtLeast(1)
    for (frame in 0 until numFrames) {
      val frameShorts = ShortArray(srcCh) { dequeueShort() }
      for (i in 0 until floatsPerFrame) {
        val v = frameShorts[minOf(i % srcCh, srcCh - 1)]
        fb.put(v.toFloat() / 32768.0f)
      }
    }
  }
}
