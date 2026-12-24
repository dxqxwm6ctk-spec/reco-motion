// Just enough of Flutter for VideoExporter.swift to compile without the app.
public protocol FlutterBinaryMessenger: AnyObject {}
public typealias FlutterResult = (Any?) -> Void
public let FlutterMethodNotImplemented: Any = 0
public final class FlutterMethodCall {
  public let method = ""
  public let arguments: Any? = nil
}
public final class FlutterError {
  public init(code: String, message: String?, details: Any?) {}
}
public final class FlutterMethodChannel {
  public init(name: String, binaryMessenger: FlutterBinaryMessenger) {}
  public func setMethodCallHandler(_ handler: ((FlutterMethodCall, @escaping FlutterResult) -> Void)?) {}
}
