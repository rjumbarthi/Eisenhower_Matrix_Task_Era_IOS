import EventKit
import Foundation

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

/// EventKit side of lib/services/apple_calendar_service.dart. Shared by the iOS
/// and macOS Runner targets. Reads every calendar; writes only events carrying
/// TaskEra's own URL, in a calendar named "TaskEra".
final class AppleCalendar {
  private static var shared: AppleCalendar?
  private static let marker = "taskera://event/"

  private let store = EKEventStore()
  private let queue = DispatchQueue(label: "taskera.calendar")
  private let channel: FlutterMethodChannel

  static func register(_ messenger: FlutterBinaryMessenger) {
    shared = AppleCalendar(messenger)
  }

  private init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "taskera/apple_calendar", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: store, queue: .main
    ) { [weak self] _ in self?.channel.invokeMethod("changed", arguments: nil) }
  }

  private var granted: Bool {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, macOS 14.0, *) { return status == .fullAccess }
    return status.rawValue == 3  // .authorized, renamed in iOS 17
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "request":
      let done: (Bool, Error?) -> Void = { [store] ok, _ in
        // A store opened before access was granted still sees no calendars.
        if ok { store.reset() }
        DispatchQueue.main.async { result(ok) }
      }
      if #available(iOS 17.0, macOS 14.0, *) {
        store.requestFullAccessToEvents(completion: done)
      } else {
        store.requestAccess(to: .event, completion: done)
      }
    case "fetch", "prepare", "apply":
      guard granted else {
        result(FlutterError(code: "denied", message: "Calendar access is off.", details: nil))
        return
      }
      queue.async {
        let reply: Any?
        do {
          switch call.method {
          case "fetch": reply = self.fetch(args)
          case "prepare": reply = try self.prepare()
          default:
            try self.apply(args)
            reply = nil
          }
        } catch {
          self.store.reset()
          reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
        }
        DispatchQueue.main.async { result(reply) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func date(_ ms: Any?) -> Date {
    Date(timeIntervalSince1970: ((ms as? NSNumber)?.doubleValue ?? 0) / 1000)
  }

  private func fetch(_ args: [String: Any]) -> [[String: Any]] {
    let range = store.predicateForEvents(withStart: date(args["from"]), end: date(args["to"]), calendars: nil)
    return store.events(matching: range).compactMap { e -> [String: Any]? in
      // Our own events are already in TaskEra.
      if e.url?.absoluteString.hasPrefix(Self.marker) == true { return nil }
      guard let start = e.startDate, let end = e.endDate else { return nil }
      return [
        "id": e.calendarItemIdentifier,
        "title": e.title ?? "",
        "calendar": e.calendar?.title ?? "",
        "color": argb(e.calendar?.cgColor),
        "start": Int(start.timeIntervalSince1970 * 1000),
        "end": Int(end.timeIntervalSince1970 * 1000),
        "allDay": e.isAllDay,
      ]
    }
  }

  private func argb(_ color: CGColor?) -> Int {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let c = color?.converted(to: space, intent: .defaultIntent, options: nil)?.components, c.count >= 3
    else { return 0xFF8E8E93 }
    func byte(_ v: CGFloat) -> Int { Int(min(1, max(0, v)) * 255) }
    return 0xFF << 24 | byte(c[0]) << 16 | byte(c[1]) << 8 | byte(c[2])
  }

  private var ours: EKCalendar? {
    store.calendars(for: .event).first { $0.title == "TaskEra" && $0.allowsContentModifications }
  }

  /// Makes sure the TaskEra calendar exists; returns whether it already did.
  private func prepare() throws -> Bool {
    if ours != nil { return true }
    // iCloud first (reaches the user's other devices), then their default, then this device.
    let sources = [
      store.sources.first { $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud") },
      store.defaultCalendarForNewEvents?.source,
      store.sources.first { $0.sourceType == .local },
    ].compactMap { $0 }
    var failure: Error = NSError(
      domain: "TaskEra", code: 1, userInfo: [NSLocalizedDescriptionKey: "No calendar account can be written to."])
    for source in sources {
      let c = EKCalendar(for: .event, eventStore: store)
      c.title = "TaskEra"
      c.source = source
      c.cgColor = CGColor(red: 0.04, green: 0.52, blue: 1, alpha: 1)
      do {
        try store.saveCalendar(c, commit: true)
        return false
      } catch { failure = error }
    }
    throw failure
  }

  private func apply(_ args: [String: Any]) throws {
    guard let calendar = ours else {
      throw NSError(
        domain: "TaskEra", code: 2, userInfo: [NSLocalizedDescriptionKey: "The TaskEra calendar is missing."])
    }
    let now = Date()
    let range = store.predicateForEvents(
      withStart: now.addingTimeInterval(-365 * 86400), end: now.addingTimeInterval(3 * 365 * 86400),
      calendars: [calendar])
    var known: [String: [EKEvent]] = [:]
    for e in store.events(matching: range) {
      guard let url = e.url?.absoluteString, url.hasPrefix(Self.marker) else { continue }
      known[String(url.dropFirst(Self.marker.count)), default: []].append(e)
    }
    for key in args["deletes"] as? [String] ?? [] {
      for e in known[key] ?? [] { try store.remove(e, span: .thisEvent, commit: false) }
    }
    for item in args["upserts"] as? [[String: Any]] ?? [] {
      guard let key = item["key"] as? String, let url = URL(string: Self.marker + key) else { continue }
      let matches = known[key] ?? []
      // Two devices may both have added it before iCloud caught up.
      for extra in matches.dropFirst() { try store.remove(extra, span: .thisEvent, commit: false) }
      let e = matches.first ?? EKEvent(eventStore: store)
      e.calendar = calendar
      e.url = url
      e.title = item["title"] as? String
      e.notes = item["notes"] as? String
      e.isAllDay = item["allDay"] as? Bool ?? false
      e.startDate = date(item["start"])
      e.endDate = date(item["end"])
      try store.save(e, span: .thisEvent, commit: false)
    }
    try store.commit()
  }
}
