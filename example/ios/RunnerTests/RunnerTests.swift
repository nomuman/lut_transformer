import Flutter
import UIKit
import XCTest

final class RunnerTests: XCTestCase {
  @MainActor
  func testSceneRegistersTheVideoEditor() throws {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    let controller = try XCTUnwrap(
      windows.compactMap { $0.rootViewController as? FlutterViewController }.first
    )
    XCTAssertTrue(controller.engine.hasPlugin("LutTransformerPlugin"))
    XCTAssertTrue(controller.engine.hasPlugin("VideoPlayerPlugin"))
    XCTAssertTrue(controller.engine.hasPlugin("GalPlugin"))
  }
}
