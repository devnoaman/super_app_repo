import AVFoundation
import CallKit
import Flutter
import PushKit
import UIKit

/// CallKit + PushKit. A VoIP push must report an incoming call immediately
/// or iOS terminates the app and eventually revokes VoIP.
final class VoipCallManager: NSObject, CXProviderDelegate, PKPushRegistryDelegate {
  static let shared = VoipCallManager()
  static let channelName = "super_app_manager/calls"

  private var channel: FlutterMethodChannel?
  private var provider: CXProvider?
  private let controller = CXCallController()
  private var pushRegistry: PKPushRegistry?
  private var started = false

  private var calls: [UUID: [String: Any]] = [:]
  private var ids: [String: UUID] = [:]
  private var pending: [String: Any]?
  private var token: String?
  private var answered: Set<UUID> = []
  private var localizedName = "Super App"

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: VoipCallManager.channelName,
      binaryMessenger: messenger
    )
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    start()
  }

  func start(localizedName: String? = nil) {
    if let localizedName, !localizedName.isEmpty {
      self.localizedName = localizedName
    }
    if started {
      configureProvider()
      return
    }
    started = true
    configureProvider()
    let registry = PKPushRegistry(queue: DispatchQueue.main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    pushRegistry = registry
  }

  private func configureProvider() {
    let config = CXProviderConfiguration()
    config.supportsVideo = true
    config.maximumCallGroups = 1
    config.maximumCallsPerCallGroup = 1
    config.supportedHandleTypes = [.generic, .phoneNumber]
    config.includesCallsInRecents = true
    if provider == nil {
      let provider = CXProvider(configuration: config)
      provider.setDelegate(self, queue: DispatchQueue.main)
      self.provider = provider
    } else {
      provider?.configuration = config
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      let args = call.arguments as? [String: Any]
      start(localizedName: args?["localizedName"] as? String)
      result(nil)
    case "reportIncoming":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "failed", message: "bad payload", details: nil))
        return
      }
      reportIncoming(args) { result(nil) }
    case "reportOutgoing":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "failed", message: "bad payload", details: nil))
        return
      }
      reportOutgoing(args)
      result(nil)
    case "endCall":
      let callId = (call.arguments as? [String: Any])?["callId"] as? String
      if let callId { end(callId: callId) }
      result(nil)
    case "updateCall":
      if let args = call.arguments as? [String: Any] {
        update(args)
      }
      result(nil)
    case "voipToken":
      result(token)
    case "takePending":
      let pending = self.pending
      self.pending = nil
      result(pending)
    case "handlePush":
      if let args = call.arguments as? [String: Any] {
        reportIncoming(args) { result(nil) }
      } else {
        result(nil)
      }
    case "endAll":
      endAll()
      result(nil)
    case "setSpeaker":
      let on = (call.arguments as? [String: Any])?["speaker"] as? Bool ?? false
      setSpeaker(on)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func reportIncoming(_ raw: [String: Any], completion: @escaping () -> Void) {
    let info = normalized(raw)
    guard let callId = info["callId"] as? String, !callId.isEmpty else {
      reportPlaceholder(completion)
      return
    }
    let uuid = uuid(for: callId)
    calls[uuid] = info
    ids[callId] = uuid
    let update = cxUpdate(info)
    provider?.reportNewIncomingCall(with: uuid, update: update) { [weak self] error in
      if error != nil {
        self?.forget(uuid)
      } else {
        self?.emit("incoming", info)
      }
      completion()
    }
  }

  func reportOutgoing(_ raw: [String: Any]) {
    var info = normalized(raw)
    info["outgoing"] = true
    guard let callId = info["callId"] as? String, !callId.isEmpty else { return }
    let uuid = uuid(for: callId)
    calls[uuid] = info
    ids[callId] = uuid
    answered.insert(uuid)
    let handleValue = (info["handle"] as? String)?.nilIfEmpty
      ?? (info["callerName"] as? String)
      ?? callId
    let handle = CXHandle(type: .generic, value: handleValue)
    let start = CXStartCallAction(call: uuid, handle: handle)
    start.isVideo = info["hasVideo"] as? Bool ?? false
    controller.request(CXTransaction(action: start)) { [weak self] _ in
      self?.provider?.reportOutgoingCall(with: uuid, connectedAt: nil)
    }
  }

  func end(callId: String) {
    guard let uuid = ids[callId] ?? UUID(uuidString: callId) else { return }
    controller.request(CXTransaction(action: CXEndCallAction(call: uuid))) { _ in }
  }

  func endAll() {
    for uuid in calls.keys {
      controller.request(CXTransaction(action: CXEndCallAction(call: uuid))) { _ in }
    }
  }

  func update(_ args: [String: Any]) {
    guard let callId = args["callId"] as? String,
          let uuid = ids[callId] else { return }
    if args["connected"] as? Bool == true {
      configureAudio()
      let outgoing = calls[uuid]?["outgoing"] as? Bool == true
      if outgoing {
        provider?.reportOutgoingCall(with: uuid, connectedAt: Date())
      } else if !answered.contains(uuid) {
        answered.insert(uuid)
        let answer = CXAnswerCallAction(call: uuid)
        controller.request(CXTransaction(action: answer)) { _ in }
      }
    }
    if let muted = args["muted"] as? Bool {
      emit(muted ? "muted" : "unmuted", calls[uuid] ?? [:])
    }
  }

  // MARK: - PushKit

  func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
    guard type == .voIP else { return }
    token = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
    channel?.invokeMethod("onVoipToken", arguments: ["token": token])
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    guard type == .voIP else { return }
    token = nil
    channel?.invokeMethod("onVoipToken", arguments: ["token": NSNull()])
  }

  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    guard type == .voIP else {
      completion()
      return
    }
    // Must report CallKit before completion returns, even if the payload
    // is malformed — otherwise iOS drops this app's VoIP entitlement.
    var info: [String: Any] = [:]
    for (key, value) in payload.dictionaryPayload {
      info["\(key)"] = value
    }
    reportIncoming(info) { completion() }
  }

  // MARK: - CallKit

  func providerDidReset(_ provider: CXProvider) {
    let leftover = calls
    calls.removeAll()
    ids.removeAll()
    answered.removeAll()
    pending = nil
    for info in leftover.values {
      emit("ended", info)
    }
  }

  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    configureAudio()
    answered.insert(action.callUUID)
    if var info = calls[action.callUUID] {
      pending = info
      emit("answered", info)
    }
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    let uuid = action.callUUID
    let info = calls[uuid] ?? [:]
    let wasAnswered = answered.contains(uuid)
    forget(uuid)
    emit(wasAnswered ? "ended" : "declined", info)
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
    emit(action.isMuted ? "muted" : "unmuted", calls[action.callUUID] ?? [:])
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
    emit(action.isOnHold ? "held" : "unheld", calls[action.callUUID] ?? [:])
    action.fulfill()
  }

  func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
    configureAudio()
  }

  // MARK: - helpers

  private func reportPlaceholder(_ completion: @escaping () -> Void) {
    let uuid = UUID()
    let update = CXCallUpdate()
    update.remoteHandle = CXHandle(type: .generic, value: localizedName)
    update.localizedCallerName = localizedName
    provider?.reportNewIncomingCall(with: uuid, update: update) { [weak self] _ in
      self?.provider?.reportCall(with: uuid, endedAt: Date(), reason: .failed)
      completion()
    }
  }

  private func normalized(_ raw: [String: Any]) -> [String: Any] {
    var info: [String: Any] = [:]
    for (key, value) in raw {
      info[key] = value
    }
    if info["callId"] == nil, let uuid = info["uuid"] as? String {
      info["callId"] = uuid
    }
    if info["callerName"] == nil {
      info["callerName"] = info["miniAppId"] ?? localizedName
    }
    if let video = info["hasVideo"] as? String {
      info["hasVideo"] = video == "true"
    }
    return info
  }

  private func cxUpdate(_ info: [String: Any]) -> CXCallUpdate {
    let update = CXCallUpdate()
    let name = info["callerName"] as? String ?? localizedName
    let handle = (info["handle"] as? String)?.nilIfEmpty ?? name
    update.remoteHandle = CXHandle(type: .generic, value: handle)
    update.localizedCallerName = name
    update.hasVideo = info["hasVideo"] as? Bool ?? false
    update.supportsHolding = true
    update.supportsGrouping = false
    update.supportsUngrouping = false
    update.supportsDTMF = false
    return update
  }

  private func uuid(for callId: String) -> UUID {
    if let existing = ids[callId] { return existing }
    if let parsed = UUID(uuidString: callId) {
      ids[callId] = parsed
      return parsed
    }
    let generated = UUID()
    ids[callId] = generated
    return generated
  }

  private func forget(_ uuid: UUID) {
    let callId = calls[uuid]?["callId"] as? String
    if let callId { ids.removeValue(forKey: callId) }
    calls.removeValue(forKey: uuid)
    answered.remove(uuid)
    if let callId, pending?["callId"] as? String == callId {
      pending = nil
    }
    if calls.isEmpty {
      speaker = false
    }
  }

  private func emit(_ action: String, _ info: [String: Any]) {
    var payload = info
    payload["action"] = action
    channel?.invokeMethod("onCallAction", arguments: payload)
  }

  private var speaker = false

  private func setSpeaker(_ on: Bool) {
    speaker = on
    configureAudio()
  }

  private func configureAudio() {
    // voiceChat grabs the session exclusively and mutes the mini app WebView.
    let session = AVAudioSession.sharedInstance()
    var options: AVAudioSession.CategoryOptions = [.allowBluetooth, .mixWithOthers]
    if speaker {
      options.insert(.defaultToSpeaker)
    }
    do {
      try session.setCategory(.playAndRecord, mode: .default, options: options)
    } catch {
      try? session.setActive(false, options: [.notifyOthersOnDeactivation])
      try? session.setCategory(.playAndRecord, mode: .default, options: options)
    }
    try? session.overrideOutputAudioPort(speaker ? .speaker : .none)
    try? session.setActive(true)
  }
}

private extension String {
  var nilIfEmpty: String? { isEmpty ? nil : self }
}
