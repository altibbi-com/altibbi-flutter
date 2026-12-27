#import "AltibbiPlugin.h"
#import <OpenTok/OpenTok.h>
#import "OpenTok.h"
#import "Video.h"

@interface AltibbiPlugin () <FLTOpenTokHostApi>
@property FLTOpenTokPlatformApi *opentokFlutterApi;
@property FlutterMethodChannel *reconnectionChannel;
@property BOOL reconnectionAware;
@end

@interface AltibbiPlugin () <OTSessionDelegate, OTSubscriberDelegate, OTPublisherDelegate>
@property (nonatomic) OTSession *session;
@property (nonatomic) OTPublisher *publisher;
@property (nonatomic) OTSubscriber *subscriber;
@end

@implementation AltibbiPlugin
OpentokVideoFactory *factory;

// MARK: Plugin initialization
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  AltibbiPlugin *instance = [[AltibbiPlugin alloc] init];
  FLTOpenTokHostApiSetup(registrar.messenger, instance);
  instance.opentokFlutterApi = [[FLTOpenTokPlatformApi alloc] initWithBinaryMessenger:registrar.messenger];
  instance.reconnectionChannel = [FlutterMethodChannel methodChannelWithName:@"com.altibbi.flutter/video_reconnection" binaryMessenger:registrar.messenger];
  __weak AltibbiPlugin *weakInstance = instance;
  [instance.reconnectionChannel setMethodCallHandler:^(FlutterMethodCall *call, FlutterResult result) {
    if ([call.method isEqualToString:@"setReconnectionAware"]) {
      weakInstance.reconnectionAware = [call.arguments isKindOfClass:[NSNumber class]] && [call.arguments boolValue];
      result(nil);
    } else {
      result(FlutterMethodNotImplemented);
    }
  }];

  factory = [[OpentokVideoFactory alloc] initWithBinaryMessenger:registrar.messenger];
  [registrar registerViewFactory:factory withId:@"opentok-video-container"];
}

- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  FLTOpenTokHostApiSetup(registrar.messenger, nil);
  [_reconnectionChannel setMethodCallHandler:nil];
  _opentokFlutterApi = nil;
}


// MARK: OpenTok flutter API methods
- (void)initSessionConfig:(nonnull FLTOpenTokConfig *)config error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  OTError *otError = nil;
  [self notifyStateChange:FLTConnectionStateWait errorDescription:nil];

  if (_session != nil) {
    OTSession *staleSession = _session;
    [self cleanupSubscriber];
    [self cleanupPublisher];
    _session = nil;
    [staleSession disconnect:nil];
  }

  _session =[[OTSession alloc] initWithApiKey:config.apiKey sessionId:config.sessionId delegate:self];
  [_session connectWithToken:config.token error:&otError];

  if (otError) {
    [self notifyStateChange:FLTConnectionStateError errorDescription:otError.localizedDescription];
  }
}

- (void)endSessionWithError:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  OTError *otError = nil;
  [_session disconnect:&otError];

  if (otError) {
    [self notifyStateChange:FLTConnectionStateError errorDescription:otError.localizedDescription];
  }
}

- (void)toggleCameraWithError:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  if ([_publisher cameraPosition] == AVCaptureDevicePositionFront) {
    [_publisher setCameraPosition:AVCaptureDevicePositionBack];
  } else {
    [_publisher setCameraPosition:AVCaptureDevicePositionFront];
  }
}

- (void)toggleAudioEnabled:(nonnull NSNumber *)enabled error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  [_publisher setPublishAudio:enabled.boolValue];
}

- (void)toggleVideoEnabled:(nonnull NSNumber *)enabled error:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  [_publisher setPublishVideo:enabled.boolValue];
}

- (void)onPauseWithError:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  return;
}

- (void)onResumeWithError:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  return;
}

- (void)onStopWithError:(FlutterError * _Nullable __autoreleasing * _Nonnull)error {
  return;
}


// MARK: OpenTok session callbacks
- (void)session:(nonnull OTSession *)session didFailWithError:(nonnull OTError *)error {
  if (session != _session) return;
  [self notifyStateChange:FLTConnectionStateError errorDescription:error.localizedDescription];
}

- (void)session:(nonnull OTSession *)session streamCreated:(nonnull OTStream *)stream {
  if (session != _session) return;
  if ([stream.streamId isEqualToString:_publisher.stream.streamId]) return;
  if (_subscriber != nil) {
    if ([stream.streamId isEqualToString:_subscriber.stream.streamId]) return;
    [self cleanupSubscriber];
  }

  OTError *otError = nil;
  _subscriber = [[OTSubscriber alloc] initWithStream:stream delegate:self];
  [session subscribe:_subscriber error:&otError];

  if (otError) {
    [self notifyStateChange:FLTConnectionStateError errorDescription:otError.localizedDescription];
  }
}

- (void)session:(nonnull OTSession *)session streamDestroyed:(nonnull OTStream *)stream {
  if (session != _session) return;
  if (![_subscriber.stream.streamId isEqualToString:stream.streamId]) return;
  [self cleanupSubscriber];
  if (!_reconnectionAware) {
    [self notifyStateChange:FLTConnectionStateLoggedOut errorDescription:nil];
  }
  [self notifyReconnection:@"remoteStreamDropped"];
}

- (void)session:(OTSession *)session connectionDestroyed:(OTConnection *)connection {
  if (session != _session) return;
  if ([_subscriber.stream.connection.connectionId isEqualToString:connection.connectionId]) {
    [self cleanupSubscriber];
  }
}

- (void)sessionDidConnect:(nonnull OTSession *)session {
  if (session != _session) return;
  OTError *otError = nil;
  [self notifyStateChange:FLTConnectionStateLoggedIn errorDescription:nil];

  OTPublisherSettings *settings = [[OTPublisherSettings alloc] init];
  settings.name = [UIDevice currentDevice].name;
  _publisher = [[OTPublisher alloc] initWithDelegate:self settings:settings];

  [_session publish:_publisher error:&otError];

  if (otError) {
    [self notifyStateChange:FLTConnectionStateError errorDescription:otError.localizedDescription];
  }

  if ([_publisher view] == nil) {
    return;
  }

  if ([factory view] == nil) {
    [factory setPublisherView:[_publisher view]];
  } else {
    [[factory view] addPublisherView:[_publisher view]];
  }
}

- (void)sessionDidBeginReconnecting:(OTSession *)session {
  if (session != _session) return;
  [self notifyReconnection:@"sessionReconnecting"];
}

- (void)sessionDidReconnect:(OTSession *)session {
  if (session != _session) return;
  [self notifyReconnection:@"sessionReconnected"];
}

- (void)sessionDidDisconnect:(nonnull OTSession *)session {
  if (session != _session) return;
  [self cleanupSubscriber];
  [self cleanupPublisher];
  _session = nil;
  [self notifyStateChange:FLTConnectionStateLoggedOut errorDescription:nil];
}


// MARK: OpenTok subscriber callbacks
- (void)subscriber:(nonnull OTSubscriberKit *)subscriber didFailWithError:(nonnull OTError *)error {
  if (subscriber != _subscriber) return;
  [self notifyStateChange:FLTConnectionStateError errorDescription:error.localizedDescription];
}

- (void)subscriberDidConnectToStream:(nonnull OTSubscriberKit *)subscriber {
  if (subscriber != _subscriber) return;
  if ([_subscriber view] == nil) {
    return;
  }

  [_subscriber setViewScaleBehavior:OTVideoViewScaleBehaviorFit];

  if ([factory view] == nil) {
    [factory setSubscriberView:[_subscriber view]];
  } else {
    [[factory view] addSubscriberView:[_subscriber view]];
  }
}

- (void)subscriberDidDisconnectFromStream:(OTSubscriberKit *)subscriber {
  if (subscriber != _subscriber) return;
  [self notifyReconnection:@"subscriberDisconnected"];
}

- (void)subscriberDidReconnectToStream:(OTSubscriberKit *)subscriber {
  if (subscriber != _subscriber) return;
  [self notifyReconnection:@"subscriberReconnected"];
}


// MARK: OpenTok publisher callbacks
- (void)publisher:(nonnull OTPublisherKit *)publisher didFailWithError:(nonnull OTError *)error {
  if (publisher != _publisher) return;
  [self notifyStateChange:FLTConnectionStateError errorDescription:error.localizedDescription];
  [self cleanupPublisher];
}

- (void)publisher:(OTPublisherKit *)publisher streamDestroyed:(OTStream *)stream {
  if (publisher != _publisher) return;
  if ([_subscriber.stream.streamId isEqualToString:stream.streamId]) {
    [self cleanupSubscriber];
  }

  [self cleanupPublisher];
}


// MARK: Private methods
- (void)notifyStateChange:(FLTConnectionState)state errorDescription:(nullable NSString *)errorDescription {
  FLTConnectionStateCallback *connectionStateCallback = [FLTConnectionStateCallback makeWithState:state errorDescription:errorDescription];
  [_opentokFlutterApi onStateUpdateConnectionState:connectionStateCallback completion:^(NSError *error) {}];
}

- (void)notifyReconnection:(NSString *)event {
  [_reconnectionChannel invokeMethod:@"onReconnectionUpdate" arguments:event];
}

- (void)cleanupPublisher {
  if (_publisher != nil && factory.publisherView == _publisher.view) {
    factory.publisherView = nil;
  }
  [_publisher.view removeFromSuperview];
  [_session unpublish:_publisher error:nil];
  _publisher = nil;
}

- (void)cleanupSubscriber {
  if (_subscriber != nil && factory.subscriberView == _subscriber.view) {
    factory.subscriberView = nil;
  }
  [_subscriber.view removeFromSuperview];
  [_session unsubscribe:_subscriber error:nil];
  _subscriber = nil;
}

@end
