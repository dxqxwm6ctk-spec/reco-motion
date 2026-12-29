import CoreVideo
import Foundation

// Just enough of Flutter for the app's video code to compile and run without the app.
public protocol FlutterBinaryMessenger: AnyObject {}
public typealias FlutterResult = (Any?) -> Void
public let FlutterMethodNotImplemented: Any = 0
public final class FlutterMethodCall {
  public let method: String
  public let arguments: Any?
  public init(_ method: String, _ arguments: Any? = nil) {
    self.method = method
    self.arguments = arguments
  }
}
public final class FlutterError {
  public let message: String?
  public init(code: String, message: String?, details: Any?) { self.message = message }
}
public final class FlutterMethodChannel {
  public typealias Handler = (FlutterMethodCall, @escaping FlutterResult) -> Void
  /// By channel name, so a test can call them like Dart does.
  public static var handlers: [String: Handler] = [:]
  private let name: String
  public init(name: String, binaryMessenger: FlutterBinaryMessenger) { self.name = name }
  public func setMethodCallHandler(_ handler: Handler?) { Self.handlers[name] = handler }
  public func invokeMethod(_ method: String, arguments: Any?) { print("   to Dart: \(method) \(arguments ?? "")") }
}
public protocol FlutterTexture: AnyObject {
  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>?
}
public protocol FlutterTextureRegistry: AnyObject {
  func register(_ texture: FlutterTexture) -> Int64
  func textureFrameAvailable(_ textureId: Int64)
  func unregisterTexture(_ textureId: Int64)
}
