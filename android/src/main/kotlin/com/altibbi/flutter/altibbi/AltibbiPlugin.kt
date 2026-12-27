package com.altibbi.flutter.altibbi

import android.content.Context
import android.opengl.GLSurfaceView
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.ViewGroup
import com.opentok.android.*

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel


/** AltibbiPlugin */
class AltibbiPlugin: FlutterPlugin, OpenTok.OpenTokHostApi {
  private lateinit var openTokPlatform: OpenTok.OpenTokPlatformApi

  private var context: Context? = null

  private var session: Session? = null
  private var publisher: Publisher? = null
  private var subscriber: Subscriber? = null

  private var reconnectionChannel: MethodChannel? = null
  private var reconnectionAware = false

  private lateinit var opentokVideoPlatformView: OpentokVideoPlatformView

  // region Lifecycle methods
  override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
    flutterPluginBinding.platformViewRegistry.registerViewFactory(
      "opentok-video-container",
      OpentokVideoFactory()
    )

    context = flutterPluginBinding.applicationContext
    opentokVideoPlatformView = OpentokVideoFactory.getViewInstance(context)

    OpenTok.OpenTokHostApi.setup(flutterPluginBinding.binaryMessenger, this)
    openTokPlatform = OpenTok.OpenTokPlatformApi(flutterPluginBinding.binaryMessenger)

    reconnectionChannel = MethodChannel(flutterPluginBinding.binaryMessenger, "com.altibbi.flutter/video_reconnection").apply {
      setMethodCallHandler { call, result ->
        if (call.method == "setReconnectionAware") {
          reconnectionAware = call.arguments as? Boolean ?: false
          result.success(null)
        } else {
          result.notImplemented()
        }
      }
    }
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    OpenTok.OpenTokHostApi.setup(binding.binaryMessenger, null)
    reconnectionChannel?.setMethodCallHandler(null)
    reconnectionChannel = null
    context = null
  }
  // endregion

  // region Opentok flutter plugin methods
  override fun initSession(config: OpenTok.OpenTokConfig) {
    notifyFlutter(OpenTok.ConnectionState.WAIT)

    val staleSession = session
    if (staleSession != null) {
      cleanUpSubscriber()
      cleanUpPublisher()
      session = null
      staleSession.disconnect()
    }

    session =Session.Builder(context, config.apiKey, config.sessionId).build()
    session?.setSessionListener(sessionListener)
    session?.setReconnectionListener(reconnectionListener)
    session?.connect(config.token)
  }

  override fun endSession() {
    session?.disconnect()
  }

  override fun toggleCamera() {
    publisher?.cycleCamera()
  }

  override fun toggleAudio(enabled: Boolean) {
    publisher?.publishAudio = enabled
  }

  override fun toggleVideo(enabled: Boolean) {
    publisher?.publishVideo = enabled
  }

  override fun onPause() {
    try {
      session?.onPause()
      AudioDeviceManager.getAudioDevice().stopCapturer()
    } catch (ex: Exception) {
      Log.e("OpenTok Flutter", ex.message ?: "Error on pause", ex.cause)
    }
  }

  override fun onResume() {
    try {
      session?.onResume()
      AudioDeviceManager.getAudioDevice().startCapturer()
    } catch (ex: Exception) {
      Log.e("OpenTok Flutter", ex.message ?: "Error on resume", ex.cause)
    }
  }

  override fun onStop() {
    publisher?.onStop()
  }
  // endregion

  // region Opentok callbacks
  private val sessionListener: Session.SessionListener = object : Session.SessionListener {
    override fun onConnected(session: Session) {
      if (session !== this@AltibbiPlugin.session) return
      publisher =Publisher.Builder(context).build().apply {
        setPublisherListener(publisherListener)

        renderer?.setStyle(
          BaseVideoRenderer.STYLE_VIDEO_SCALE,
          BaseVideoRenderer.STYLE_VIDEO_FILL
        )

        view.layoutParams = ViewGroup.LayoutParams(
          ViewGroup.LayoutParams.MATCH_PARENT,
          ViewGroup.LayoutParams.MATCH_PARENT
        )
        opentokVideoPlatformView.publisherContainer.addView(view)

        if (view is GLSurfaceView) {
          (view as GLSurfaceView).setZOrderOnTop(true)
        }
      }

      notifyFlutter(OpenTok.ConnectionState.LOGGED_IN)

      session.publish(publisher)
    }

    override fun onDisconnected(session: Session) {
      if (session !== this@AltibbiPlugin.session) return
      cleanUpSubscriber()
      cleanUpPublisher()
      this@AltibbiPlugin.session = null
      notifyFlutter(OpenTok.ConnectionState.LOGGED_OUT)
    }

    override fun onStreamReceived(session: Session, stream: Stream) {
      if (session !== this@AltibbiPlugin.session) return
      if (stream.streamId.equals(publisher?.stream?.streamId)) return
      if (subscriber != null) {
        if (stream.streamId == subscriber?.stream?.streamId) return
        cleanUpSubscriber()
      }

      subscriber = Subscriber.Builder(context, stream).build().also {
        it.renderer?.setStyle(
          BaseVideoRenderer.STYLE_VIDEO_SCALE,
          BaseVideoRenderer.STYLE_VIDEO_FIT
        )
        it.setSubscriberListener(subscriberListener)
        it.setStreamListener(subscriberStreamListener)
      }

      session.subscribe(subscriber)
      opentokVideoPlatformView.subscriberContainer.addView(subscriber?.view)
    }

    override fun onStreamDropped(session: Session, stream: Stream) {
      if (session !== this@AltibbiPlugin.session) return
      if (subscriber == null || subscriber?.stream?.streamId != stream.streamId) return
      cleanUpSubscriber()
      notifyReconnection("remoteStreamDropped")
    }

    override fun onError(session: Session, opentokError: OpentokError) {
      if (session !== this@AltibbiPlugin.session) return
      notifyFlutter(OpenTok.ConnectionState.ERROR, opentokError.message)
    }
  }

  private val publisherListener: PublisherKit.PublisherListener =
    object : PublisherKit.PublisherListener {
      override fun onStreamCreated(publisherKit: PublisherKit, stream: Stream) {}

      override fun onStreamDestroyed(publisherKit: PublisherKit, stream: Stream) {
        if (publisherKit !== publisher) return
        cleanUpPublisher()
      }

      override fun onError(publisherKit: PublisherKit, opentokError: OpentokError) {
        if (publisherKit !== publisher) return
        notifyFlutter(OpenTok.ConnectionState.ERROR, opentokError.message)
        cleanUpPublisher()
      }
    }

  private val subscriberListener: SubscriberKit.SubscriberListener =
    object : SubscriberKit.SubscriberListener {
      override fun onConnected(subscriberKit: SubscriberKit) {}

      override fun onDisconnected(subscriberKit: SubscriberKit) {
        if (subscriber != null && subscriberKit !== subscriber) return
        if (!reconnectionAware) {
          notifyFlutter(OpenTok.ConnectionState.LOGGED_OUT)
        }
      }

      override fun onError(subscriberKit: SubscriberKit, opentokError: OpentokError) {
        if (subscriberKit !== subscriber) return
        notifyFlutter(OpenTok.ConnectionState.ERROR, opentokError.message)
      }
    }

  private val subscriberStreamListener: SubscriberKit.StreamListener =
    object : SubscriberKit.StreamListener {
      override fun onReconnected(subscriberKit: SubscriberKit) {
        if (subscriberKit !== subscriber) return
        notifyReconnection("subscriberReconnected")
      }

      override fun onDisconnected(subscriberKit: SubscriberKit) {
        if (subscriberKit !== subscriber) return
        notifyReconnection("subscriberDisconnected")
      }

      override fun onAudioEnabled(subscriberKit: SubscriberKit) {}

      override fun onAudioDisabled(subscriberKit: SubscriberKit) {}
    }

  private val reconnectionListener: Session.ReconnectionListener =
    object : Session.ReconnectionListener {
      override fun onReconnecting(session: Session) {
        if (session !== this@AltibbiPlugin.session) return
        notifyReconnection("sessionReconnecting")
      }

      override fun onReconnected(session: Session) {
        if (session !== this@AltibbiPlugin.session) return
        notifyReconnection("sessionReconnected")
      }
    }
  // endregion

  // region Private methods
  private fun notifyFlutter(
    state: OpenTok.ConnectionState,
    errorDescription: String? = null
  ) {
    val connectionStateCallback: OpenTok.ConnectionStateCallback =
      OpenTok.ConnectionStateCallback.Builder().setState(state)
        .setErrorDescription(errorDescription)
        .build()
    Handler(Looper.getMainLooper()).post {
      openTokPlatform.onStateUpdate(connectionStateCallback) {}
    }
  }

  private fun notifyReconnection(event: String) {
    Handler(Looper.getMainLooper()).post {
      reconnectionChannel?.invokeMethod("onReconnectionUpdate", event)
    }
  }

  private fun cleanUpPublisher() {
    opentokVideoPlatformView.publisherContainer.removeAllViews()
    if (publisher != null) {
      session?.unpublish(publisher)
      // OnStop method is called to release the hardware resource (e.g. camera, microphone)
      publisher?.onStop()
      publisher = null
    }
  }

  private fun cleanUpSubscriber() {
    opentokVideoPlatformView.subscriberContainer.removeAllViews()
    if (subscriber != null) {
      session?.unsubscribe(subscriber)
      subscriber = null
    }
  }
  // endregion
}
