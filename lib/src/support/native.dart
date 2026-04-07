// Copyright 2024 LiveKit, Inc.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, MethodCall;

import 'package:meta/meta.dart';

import '../logger.dart';
import '../managers/broadcast_manager.dart';
import 'native_audio.dart';

// Method channel methods to call native code.
class Native {
  @internal
  static final channel = _createChannel();

  static MethodChannel _createChannel() {
    final channel = MethodChannel('livekit_client');
    channel.setMethodCallHandler(_handleMethodCall);
    return channel;
  }

  @internal
  static bool bypassVoiceProcessing = false;

  @internal
  static Future<bool> configureAudio(NativeAudioConfiguration configuration) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'configureNativeAudio',
        configuration.toMap(),
      );
      return result == true;
    } catch (error) {
      logger.warning('configureNativeAudio did throw $error');
      return false;
    }
  }

  @internal
  static Future<bool> startVisualizer(
    String trackId, {
    bool isCentered = true,
    int barCount = 7,
    String visualizerId = '',
    bool smoothTransition = true,
  }) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'startVisualizer',
        <String, dynamic>{
          'trackId': trackId,
          'isCentered': isCentered,
          'barCount': barCount,
          'visualizerId': visualizerId,
          'smoothTransition': smoothTransition,
        },
      );
      return result == true;
    } catch (error) {
      logger.warning('startVisualizer did throw $error');
      return false;
    }
  }

  @internal
  static Future<void> stopVisualizer(String trackId, {required String visualizerId}) async {
    try {
      await channel.invokeMethod<void>(
        'stopVisualizer',
        <String, dynamic>{
          'trackId': trackId,
          'visualizerId': visualizerId,
        },
      );
    } catch (error) {
      logger.warning('stopVisualizer did throw $error');
    }
  }

  @internal
  static Future<bool> startAudioRenderer({
    required String trackId,
    required String rendererId,
    required Map<String, dynamic> format,
  }) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'startAudioRenderer',
        <String, dynamic>{
          'trackId': trackId,
          'rendererId': rendererId,
          'format': format,
        },
      );
      return result == true;
    } catch (error) {
      logger.warning('startAudioRenderer did throw $error');
      return false;
    }
  }

  @internal
  static Future<void> stopAudioRenderer({
    required String rendererId,
  }) async {
    try {
      await channel.invokeMethod<void>(
        'stopAudioRenderer',
        <String, dynamic>{
          'rendererId': rendererId,
        },
      );
    } catch (error) {
      logger.warning('stopAudioRenderer did throw $error');
    }
  }

  /// Returns OS's version as a string
  /// Currently only for iOS, macOS
  @internal
  static Future<String?> osVersionString() async {
    try {
      return await channel.invokeMethod<String>(
        'osVersionString',
        <String, dynamic>{},
      );
    } catch (error) {
      logger.warning('appleOSVersionString did throw error: ${error}');
    }
    return null;
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'broadcastStateChanged':
        if (call.arguments is! bool) {
          logger.warning('broadcastStateChanged did not receive bool');
          return null;
        }
        _broadcastStateChanged(call.arguments as bool);
        return null;
      default:
        logger.warning('Method ${call.method} is not implemented.');
        return null;
    }
  }

  static void _broadcastStateChanged(bool isBroadcasting) {
    BroadcastManager().broadcastStateChanged(isBroadcasting);
  }

  @internal
  static Future<void> broadcastRequestActivation() async {
    try {
      await channel.invokeMethod('broadcastRequestActivation', <String, dynamic>{});
    } catch (error) {
      logger.warning('broadcastRequestActivation did throw error: ${error}');
    }
  }

  @internal
  static Future<void> broadcastRequestStop() async {
    try {
      await channel.invokeMethod('broadcastRequestStop', <String, dynamic>{});
    } catch (error) {
      logger.warning('broadcastRequestStop did throw error: ${error}');
    }
  }

  /// Creates a custom (externally fed) local audio track on an existing WebRTC [streamId]
  /// from [rtc.createLocalMediaStream]. Android and iOS only.
  @internal
  static Future<Map<String, dynamic>> createCustomAudioTrackOnStream({
    required String streamId,
    required String name,
    required bool muted,
    required int sampleRate,
    required int channels,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw UnsupportedError('createCustomAudioTrackOnStream is only supported on Android and iOS');
    }
    final raw = await channel.invokeMethod<dynamic>(
      'createCustomAudioTrack',
      <String, dynamic>{
        'streamId': streamId,
        'name': name,
        'muted': muted,
        'sampleRate': sampleRate,
        'channels': channels,
      },
    );
    if (raw is! Map) {
      throw StateError('createCustomAudioTrack: invalid native response');
    }
    return Map<String, dynamic>.from(raw);
  }

  /// Pushes one chunk of 16-bit little-endian PCM for a custom audio track.
  static Future<void> pushCustomAudioPcm({
    required String trackId,
    required Uint8List data,
    int sampleRate = 48000,
    int channels = 1,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw UnsupportedError('pushCustomAudioPcm is only supported on Android and iOS');
    }
    await channel.invokeMethod<void>(
      'pushCustomAudioPcm',
      <String, dynamic>{
        'trackId': trackId,
        'data': data,
        'sampleRate': sampleRate,
        'channels': channels,
      },
    );
  }

  @internal
  static Future<void> disposeCustomAudioTrack({required String trackId}) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    try {
      await channel.invokeMethod<void>(
        'disposeCustomAudioTrack',
        <String, dynamic>{'trackId': trackId},
      );
    } catch (error) {
      logger.warning('disposeCustomAudioTrack did throw $error');
    }
  }
}

// Initialize the channel before first reference so method calls can be handled.
// ignore: unused_element
final _channelInitializer = Native.channel;
